import AppIntents
import SwiftUI
import WidgetKit
import FanDeckShared

enum FanControlIntentError: LocalizedError {
    case helperUnavailable(String)
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .helperUnavailable:
            return "无法连接 FanDeck 常驻助手，请先打开 FanDeck 并启用一次。"
        case .rejected(let message):
            return message
        }
    }
}

struct SetFanModeIntent: AppIntent {
    static var title: LocalizedStringResource = "设置风扇转速"
    static var description = IntentDescription("把两个风扇切换到指定的 FanDeck 转速档位。")
    static var openAppWhenRun: Bool = false

    /// String raw value keeps the intent serialization simple and stable.
    var presetRawValue: String

    init() {
        self.presetRawValue = FanPreset.low.rawValue
    }

    init(preset: FanPreset) {
        self.presetRawValue = preset.rawValue
    }

    func perform() async throws -> some IntentResult {
        let preset = FanPreset(rawValue: presetRawValue) ?? .follow
        do {
            _ = try await HelperClient.setMode(preset, timeout: 8)
            return .result()
        } catch let error as HelperClientError {
            switch error {
            case .unavailable(let detail):
                throw FanControlIntentError.helperUnavailable(detail)
            case .rejected(let message):
                throw FanControlIntentError.rejected(message)
            case .invalidResponse:
                throw FanControlIntentError.rejected("常驻助手返回了无法识别的数据")
            }
        } catch {
            throw FanControlIntentError.helperUnavailable(error.localizedDescription)
        }
    }
}

struct FanControlWidget: ControlWidget {
    var preset: FanPreset = .follow

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.fandeck.FanDeck.control.\(preset.rawValue)") {
            ControlWidgetButton(action: SetFanModeIntent(preset: preset)) {
                Label {
                    Text(controlTitle)
                } icon: {
                    Image(systemName: preset.symbolName)
                }
            }
        }
        .displayName(displayName)
        .description(controlDescription)
    }

    private var controlTitle: String {
        switch preset {
        case .follow: return "跟随系统"
        case .low: return "低速"
        case .medium: return "中速"
        case .high: return "高速"
        }
    }

    private var displayName: LocalizedStringResource {
        switch preset {
        case .follow: return "FanDeck · 跟随系统"
        case .low: return "FanDeck · 低速"
        case .medium: return "FanDeck · 中速"
        case .high: return "FanDeck · 高速"
        }
    }

    private var controlDescription: LocalizedStringResource {
        switch preset {
        case .follow: return "恢复 macOS 自动风扇控制，不写入风扇转速。"
        case .low: return "切换到主程序中保存的低速目标（出厂默认约 2,500 RPM），适合安静散热。"
        case .medium: return "切换到主程序中保存的中速目标（出厂默认约 3,500 RPM），均衡散热。"
        case .high: return "切换到主程序中保存的高速目标（出厂默认约 5,500 RPM），适合高负载散热。"
        }
    }
}
