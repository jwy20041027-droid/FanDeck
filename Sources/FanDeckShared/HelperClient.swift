import Foundation

/// The Objective-C XPC protocol implemented by the root helper.
@objc public protocol FanHelperXPC {
    func perform(_ request: Data, withReply reply: @escaping (Data) -> Void)
}

public enum HelperClientError: LocalizedError, Sendable {
    case unavailable(String)
    case invalidResponse
    case rejected(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable(let detail):
            return "无法连接常驻助手（\(detail)）"
        case .invalidResponse:
            return "常驻助手返回了无法识别的数据"
        case .rejected(let message):
            return message
        }
    }
}

private final class ReplyOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    private let continuation: CheckedContinuation<HelperReply, Error>

    init(_ continuation: CheckedContinuation<HelperReply, Error>) {
        self.continuation = continuation
    }

    func finish(_ result: Result<HelperReply, Error>) {
        lock.lock()
        if done {
            lock.unlock()
            return
        }
        done = true
        lock.unlock()
        continuation.resume(with: result)
    }
}

/// Lightweight one-shot XPC client shared by the app, the menu bar panel and
/// the Control Center extension. Every request uses its own short-lived
/// connection, so a restarted helper is picked up automatically.
public enum HelperClient {
    public static func send(_ request: HelperRequest, timeout: TimeInterval = 4.0) async throws -> HelperReply {
        let requestData: Data
        do {
            requestData = try JSONEncoder().encode(request)
        } catch {
            throw HelperClientError.invalidResponse
        }

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<HelperReply, Error>) in
            let once = ReplyOnce(continuation)
            let connection = NSXPCConnection(machServiceName: FanDeckConstants.machServiceName, options: .privileged)
            connection.remoteObjectInterface = NSXPCInterface(with: FanHelperXPC.self)

            func finish(_ result: Result<HelperReply, Error>, invalidate: Bool = true) {
                once.finish(result)
                if invalidate { connection.invalidate() }
            }

            connection.interruptionHandler = {
                finish(.failure(HelperClientError.unavailable("连接被中断")))
            }
            connection.invalidationHandler = {
                finish(.failure(HelperClientError.unavailable("常驻助手未运行")))
            }
            connection.resume()

            guard let proxy = connection.remoteObjectProxyWithErrorHandler({ error in
                finish(.failure(HelperClientError.unavailable(error.localizedDescription)))
            }) as? FanHelperXPC else {
                finish(.failure(HelperClientError.unavailable("无法创建 XPC 代理")))
                return
            }

            proxy.perform(requestData) { replyData in
                do {
                    let reply = try JSONDecoder().decode(HelperReply.self, from: replyData)
                    finish(.success(reply))
                } catch {
                    finish(.failure(HelperClientError.invalidResponse))
                }
            }

            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + timeout) {
                finish(.failure(HelperClientError.unavailable("请求超时")))
            }
        }
    }

    public static func ping(timeout: TimeInterval = 1.5) async throws -> Bool {
        let reply = try await send(HelperRequest(action: .ping), timeout: timeout)
        return reply.ok
    }

    public static func fetchState(timeout: TimeInterval = 2.0) async throws -> FanState {
        let reply = try await send(HelperRequest(action: .getState), timeout: timeout)
        guard reply.ok, let state = reply.state else {
            throw HelperClientError.rejected(reply.error ?? "无法读取风扇状态")
        }
        return state
    }

    @discardableResult
    public static func setMode(_ preset: FanPreset, timeout: TimeInterval = 6.0) async throws -> FanState {
        let reply = try await send(HelperRequest(action: .setMode, preset: preset), timeout: timeout)
        guard reply.ok else {
            throw HelperClientError.rejected(reply.error ?? "切换档位失败")
        }
        if let state = reply.state { return state }
        return try await fetchState()
    }

    /// Saves a custom target for one of the three adjustable presets. When that
    /// preset is active, the helper applies the new speed immediately.
    @discardableResult
    public static func setRPM(_ preset: FanPreset, rpm: Int, timeout: TimeInterval = 8.0) async throws -> FanState {
        let reply = try await send(HelperRequest(action: .setRPM, preset: preset, rpm: rpm), timeout: timeout)
        guard reply.ok else {
            throw HelperClientError.rejected(reply.error ?? "设置自定义转速失败")
        }
        if let state = reply.state { return state }
        return try await fetchState()
    }
}
