import Foundation
import FanDeckShared

final class HelperService: NSObject, FanHelperXPC, NSXPCListenerDelegate {
    private let controller: FanController

    init(controller: FanController) {
        self.controller = controller
    }

    // MARK: NSXPCListenerDelegate

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        newConnection.exportedInterface = NSXPCInterface(with: FanHelperXPC.self)
        newConnection.exportedObject = self
        newConnection.resume()
        return true
    }

    // MARK: FanHelperXPC

    func perform(_ request: Data, withReply reply: @escaping (Data) -> Void) {
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        guard let decoded = try? decoder.decode(HelperRequest.self, from: request) else {
            let failure = HelperReply(ok: false, state: nil, error: "无法解析控制请求")
            reply((try? encoder.encode(failure)) ?? Data())
            return
        }
        controller.handle(decoded) { response in
            if let data = try? encoder.encode(response) {
                reply(data)
            } else {
                let failure = HelperReply(ok: false, state: nil, error: "无法编码助手回复")
                reply((try? encoder.encode(failure)) ?? Data())
            }
        }
    }
}
