import Foundation
import FanDeckShared

enum Installer {
    private static let helperLabel = FanDeckConstants.helperBundleID

    static func run(_ arguments: [String]) -> Int32 {
        guard geteuid() == 0 else {
            print("FANDECK_INSTALL_ERROR: 安装助手必须以管理员身份运行")
            return 1
        }
        do {
            let command = arguments.count >= 2 ? arguments[1] : "--install"
            switch command {
            case "--install":
                try install(appBundlePath: arguments.count >= 3 ? arguments[2] : nil)
                print("FANDECK_INSTALL_OK")
                return 0
            case "--uninstall":
                try uninstall()
                print("FANDECK_UNINSTALL_OK")
                return 0
            default:
                print("FANDECK_INSTALL_ERROR: 未知命令 \(command)")
                return 2
            }
        } catch {
            print("FANDECK_INSTALL_ERROR: \(error.localizedDescription)")
            return 1
        }
    }

    // MARK: Install

    private static func install(appBundlePath: String?) throws {
        let fm = FileManager.default
        let sourceURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        guard fm.isExecutableFile(atPath: sourceURL.path) else {
            throw InstallerError("找不到内置助手：\(sourceURL.path)")
        }

        if let appBundlePath {
            log("installing helper from app bundle: \(appBundlePath)")
        }

        // 1. Privileged helper binary
        let toolsDir = (FanDeckConstants.helperExecutablePath as NSString).deletingLastPathComponent
        try ensureDirectory(toolsDir)
        let helperURL = URL(fileURLWithPath: FanDeckConstants.helperExecutablePath)
        let stagedHelper = helperURL.appendingPathExtension("new")
        try? fm.removeItem(at: stagedHelper)
        try fm.copyItem(at: sourceURL, to: stagedHelper)
        try setOwnerAndMode(stagedHelper.path, mode: 0o755)
        try atomicReplace(helperURL, with: stagedHelper)
        try setOwnerAndMode(helperURL.path, mode: 0o755)
        log("installed helper binary at \(helperURL.path)")

        // 2. Support directory
        try ensureDirectory(FanDeckConstants.supportDirectory)
        if !fm.fileExists(atPath: FanDeckConstants.logPath) {
            fm.createFile(atPath: FanDeckConstants.logPath, contents: nil)
        }
        try setOwnerAndMode(FanDeckConstants.logPath, mode: 0o644)

        // 3. Stop the previous instance (ignored when nothing is loaded yet)
        stopService()
        usleep(300_000)

        // 4. LaunchDaemon property list
        let plist: [String: Any] = [
            "Label": helperLabel,
            "ProgramArguments": [FanDeckConstants.helperExecutablePath],
            "RunAtLoad": true,
            "KeepAlive": true,
            "ThrottleInterval": 3,
            "ProcessType": "Interactive",
            "MachServices": [FanDeckConstants.machServiceName: true],
            "StandardOutPath": FanDeckConstants.logPath,
            "StandardErrorPath": FanDeckConstants.logPath
        ]
        let plistURL = URL(fileURLWithPath: FanDeckConstants.launchDaemonPath)
        let stagedPlist = plistURL.appendingPathExtension("new")
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: stagedPlist, options: .atomic)
        try setOwnerAndMode(stagedPlist.path, mode: 0o644)
        try atomicReplace(plistURL, with: stagedPlist)
        try setOwnerAndMode(plistURL.path, mode: 0o644)
        log("wrote launch daemon plist at \(plistURL.path)")

        // 5. Load the daemon. `bootstrap` can briefly race with `bootout`.
        var lastMessage = ""
        for attempt in 0..<4 {
            let result = runProcess("/bin/launchctl", ["bootstrap", "system", plistURL.path])
            if result.status == 0 {
                _ = runProcess("/bin/launchctl", ["enable", "system/\(helperLabel)"])
                log("bootstrapped \(helperLabel)")
                return
            }
            lastMessage = result.output
            if attempt < 3 {
                _ = runProcess("/bin/launchctl", ["bootout", "system/\(helperLabel)"])
                usleep(500_000)
            }
        }
        throw InstallerError("无法启动常驻助手：\(lastMessage.trimmingCharacters(in: .whitespacesAndNewlines))")
    }

    // MARK: Uninstall

    private static func uninstall() throws {
        let fm = FileManager.default
        stopService()
        usleep(300_000)

        // Best effort: put the fans back under macOS control before removing files.
        if let smc = try? SMControl() {
            for index in 0..<smc.fanCount {
                try? smc.setAutomatic(index: index)
            }
        }

        for path in [FanDeckConstants.launchDaemonPath, FanDeckConstants.helperExecutablePath] {
            if fm.fileExists(atPath: path) {
                try fm.removeItem(atPath: path)
                log("removed \(path)")
            }
        }
        if fm.fileExists(atPath: FanDeckConstants.supportDirectory) {
            try fm.removeItem(atPath: FanDeckConstants.supportDirectory)
        }
    }

    // MARK: Helpers

    private static func stopService() {
        _ = runProcess("/bin/launchctl", ["bootout", "system/\(helperLabel)"])
    }

    private static func ensureDirectory(_ path: String) throws {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        if !fm.fileExists(atPath: path, isDirectory: &isDir) {
            try fm.createDirectory(atPath: path, withIntermediateDirectories: true)
        }
        try setOwnerAndMode(path, mode: 0o755)
    }

    /// POSIX `rename(2)` atomically replaces an existing file in a root-owned
    /// directory, including a running helper binary. `FileManager.replaceItemAt`
    /// fails here on newer macOS releases when the destination already exists.
    private static func atomicReplace(_ destination: URL, with staged: URL) throws {
        if rename(staged.path, destination.path) != 0 {
            throw InstallerError("替换 \(destination.path) 失败：\(String(cString: strerror(errno)))")
        }
    }

    static func setOwnerAndMode(_ path: String, mode: mode_t) throws {
        if chown(path, 0, 0) != 0 {
            throw InstallerError("chown \(path) 失败：\(String(cString: strerror(errno)))")
        }
        if chmod(path, mode) != 0 {
            throw InstallerError("chmod \(path) 失败：\(String(cString: strerror(errno)))")
        }
    }

    struct ProcessResult {
        let status: Int32
        let output: String
    }

    @discardableResult
    static func runProcess(_ executable: String, _ arguments: [String]) -> ProcessResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return ProcessResult(status: process.terminationStatus,
                                 output: String(decoding: data, as: UTF8.self))
        } catch {
            return ProcessResult(status: -1, output: error.localizedDescription)
        }
    }

    static func log(_ message: String) {
        let formatter = ISO8601DateFormatter()
        let line = "[\(formatter.string(from: Date()))] [installer] \(message)\n"
        if let data = line.data(using: .utf8) {
            FileHandle.standardError.write(data)
        }
    }
}

struct InstallerError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
