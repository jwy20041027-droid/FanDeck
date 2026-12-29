import Foundation
import FanDeckShared

signal(SIGPIPE, SIG_IGN)

let arguments = CommandLine.arguments
if arguments.count >= 2, arguments[1] == "--install" || arguments[1] == "--uninstall" {
    exit(Installer.run(arguments))
}
if arguments.count >= 2, arguments[1] == "--version" {
    print("FanDeckHelper \(FanDeckConstants.version) (build \(FanDeckConstants.build))")
    exit(0)
}
if arguments.count >= 2, arguments[1] == "--help" {
    print("""
    FanDeckHelper \(FanDeckConstants.version)
      无参数             作为 root 常驻助手运行（由 launchd 启动）
      --install [app]    安装并启动常驻助手（需要管理员权限）
      --uninstall        恢复自动风扇并卸载常驻助手（需要管理员权限）
      --version          显示版本
    """)
    exit(0)
}

let controller = FanController()
let service = HelperService(controller: controller)
let listener = NSXPCListener(machServiceName: FanDeckConstants.machServiceName)
listener.delegate = service
listener.resume()
RunLoop.main.run()
