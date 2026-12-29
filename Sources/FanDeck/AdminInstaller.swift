import Foundation
import FanDeckAuth
import FanDeckShared

enum AdminInstallerError: LocalizedError, Sendable {
    case helperNotFound
    case authorization(String)
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case .helperNotFound:
            return "应用包内未找到 FanDeckHelper，请重新构建并安装 FanDeck.app。"
        case .authorization(let message):
            return message
        case .commandFailed(let message):
            return message
        }
    }
}

/// Installs or removes the root helper through the system authorization dialog.
/// The helper itself runs as a persistent LaunchDaemon, so this dialog appears
/// once per installation — never when switching fan presets afterwards.
enum AdminInstaller {
    enum Mode {
        case install
        case uninstall

        var arguments: [String] {
            switch self {
            case .install: return ["--install", Bundle.main.bundlePath]
            case .uninstall: return ["--uninstall"]
            }
        }

        var successMarker: String {
            switch self {
            case .install: return "FANDECK_INSTALL_OK"
            case .uninstall: return "FANDECK_UNINSTALL_OK"
            }
        }

        var failurePrefix: String {
            switch self {
            case .install: return "FANDECK_INSTALL_ERROR:"
            case .uninstall: return "FANDECK_UNINSTALL_ERROR:"
            }
        }

        var fallbackFailure: String {
            switch self {
            case .install: return "安装常驻助手失败"
            case .uninstall: return "卸载常驻助手失败"
            }
        }
    }

    static func install() async -> Result<String, AdminInstallerError> {
        await run(mode: .install)
    }

    static func uninstall() async -> Result<String, AdminInstallerError> {
        await run(mode: .uninstall)
    }

    static func locateHelper() -> String? {
        let fm = FileManager.default
        let bundle = Bundle.main.bundleURL
        let urls = [
            bundle.appendingPathComponent("Contents/Library/LaunchServices/FanDeckHelper"),
            bundle.appendingPathComponent("Contents/Resources/FanDeckHelper"),
            bundle.appendingPathComponent("Contents/MacOS/FanDeckHelper")
        ]
        return urls.map(\.path).first { fm.isExecutableFile(atPath: $0) }
    }

    private static func run(mode: Mode) async -> Result<String, AdminInstallerError> {
        guard let helper = locateHelper() else {
            return .failure(.helperNotFound)
        }
        let arguments = [helper] + mode.arguments

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = runBlocking(arguments: arguments, mode: mode)
                continuation.resume(returning: result)
            }
        }
    }

    private static func runBlocking(arguments: [String], mode: Mode) -> Result<String, AdminInstallerError> {
        var cArguments: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
        defer {
            for pointer in cArguments.dropLast() {
                if let pointer { free(pointer) }
            }
        }

        var pipe: UnsafeMutablePointer<FILE>?
        var errorBuffer = [CChar](repeating: 0, count: 1024)
        let status: Int32 = arguments[0].withCString { toolPath in
            cArguments.withUnsafeMutableBufferPointer { argv in
                errorBuffer.withUnsafeMutableBufferPointer { error in
                    fandeck_run_as_admin(toolPath, argv.baseAddress, &pipe, error.baseAddress, error.count)
                }
            }
        }

        if status != 0 {
            return .failure(.authorization(authorizationMessage(status: status, rawBuffer: errorBuffer)))
        }

        guard let pipe else {
            return .failure(.commandFailed("\(mode.fallbackFailure)：授权进程没有返回输出管道"))
        }
        let output = drain(pipe)
        fclose(pipe)
        return parse(output: output, mode: mode)
    }

    private static func drain(_ pipe: UnsafeMutablePointer<FILE>) -> String {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return fread(base, 1, raw.count, pipe)
            }
            if count > 0 {
                data.append(contentsOf: buffer[0..<count])
            } else {
                break
            }
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func parse(output: String, mode: Mode) -> Result<String, AdminInstallerError> {
        let lines = output
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }

        if lines.contains(where: { $0.contains(mode.successMarker) }) {
            return .success(output)
        }
        if let line = lines.first(where: { $0.contains(mode.failurePrefix) }),
           let range = line.range(of: mode.failurePrefix) {
            let message = line[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            return .failure(.commandFailed(message.isEmpty ? mode.fallbackFailure : message))
        }
        let tail = lines.filter { !$0.isEmpty }.suffix(3).joined(separator: "\n")
        return .failure(.commandFailed(tail.isEmpty ? "\(mode.fallbackFailure)（助手未返回结果）" : "\(mode.fallbackFailure)：\(tail)"))
    }

    private static func authorizationMessage(status: Int32, rawBuffer: [CChar]) -> String {
        switch status {
        case -60006:
            return "已取消管理员授权，常驻助手尚未启用。"
        case -60005:
            return "管理员授权被拒绝，常驻助手尚未启用。"
        case -60007:
            return "系统当前不允许显示授权窗口，请在前台重试。"
        case -60008:
            return "系统授权会话异常，请稍后重试。"
        default:
            let detail = rawBuffer.withUnsafeBufferPointer { pointer -> String in
                guard let base = pointer.baseAddress else { return "" }
                return String(cString: base)
            }
            return detail.isEmpty ? "管理员授权未完成（错误码 \(status)）" : detail
        }
    }
}
