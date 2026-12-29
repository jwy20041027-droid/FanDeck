import Foundation
import FanDeckShared

func usage() -> Never {
    print("""
    FanDeckCtl \(FanDeckConstants.version) — FanDeck 命令行工具

    用法:
      fandeck status [--json]           读取当前档位和各风扇转速
      fandeck set <follow|low|medium|high> [--wait 秒数] [--json]
                                        切换档位；follow 恢复系统控制
      fandeck set-rpm <low|medium|high> <RPM> [--json]
                                        保存自定义目标转速；若该档当前生效则立即应用
      fandeck sensors [--json]          读取 CPU / GPU / SSD / 电池温度与本机功率（只读）
      fandeck probe [--json]            直接通过 AppleSMC 诊断（只读）
      fandeck --help

    档位:
      follow   跟随系统（默认；不写入转速）
      low      默认约 2,500 RPM（可自定义）
      medium   默认约 3,500 RPM（可自定义）
      high     默认约 5,500 RPM（可自定义）
    """)
    exit(0)
}

func presetFromArgument(_ text: String) -> FanPreset? {
    switch text.lowercased() {
    case "follow", "auto", "system", "0": return .follow
    case "low", "1", "2500": return .low
    case "medium", "mid", "2", "3500": return .medium
    case "high", "3", "5500": return .high
    default: return nil
    }
}

func printState(_ state: FanState, json: Bool) {
    if json {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(state), let text = String(data: data, encoding: .utf8) {
            print(text)
        }
        return
    }
    let modeText: String
    if state.selected == .follow {
        modeText = "跟随系统（自动）"
    } else if state.safetyOverride {
        modeText = "跟随系统（安全回退）"
    } else {
        let target = state.targetRPM(for: state.selected) ?? 0
        modeText = "\(state.selected.title) · 目标约 \(state.selected.speedText(rpm: target)) RPM"
    }
    print("FanDeck \(state.helperVersion) · 档位: \(modeText)")
    if let reason = state.safetyReason, state.safetyOverride {
        print("安全提示: \(reason)")
    }
    for fan in state.fans {
        print(String(format: "风扇 %d: 实际 %.0f RPM · 目标 %.0f RPM · 模式 %d · 范围 %.0f–%.0f RPM",
                     fan.index, fan.actualRPM, fan.targetRPM, fan.mode, fan.minRPM, fan.maxRPM))
    }
    for preset in FanPreset.adjustableCases {
        guard let custom = state.customRPMs?[preset.rawValue] else { continue }
        print("自定义（\(preset.title)）: \(FanPreset.formatRPM(custom)) RPM")
    }
    if let telemetry = state.telemetry {
        print("传感器: \(telemetryLine(telemetry))")
    } else {
        print("传感器: 暂无数据（旧版常驻助手或不支持的机型）")
    }
}

func telemetryValue(_ value: Double?, unit: String) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%.1f%@", value, unit)
}

func telemetryLine(_ telemetry: FanTelemetry) -> String {
    let cpu = telemetryValue(telemetry.cpuTempC, unit: "°C")
    let gpu = telemetryValue(telemetry.gpuTempC, unit: "°C")
    let ssd = telemetryValue(telemetry.ssdTempC, unit: "°C")
    let battery = telemetryValue(telemetry.batteryTempC, unit: "°C")
    let power = telemetryValue(telemetry.systemPowerW, unit: " W")
    return "CPU \(cpu) · GPU \(gpu) · SSD \(ssd) · 电池 \(battery) · 本机功率 \(power)"
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard let command = arguments.first else { usage() }
let rest = Array(arguments.dropFirst())
let wantsJSON = rest.contains("--json")

if command == "--help" || command == "-h" || command == "help" { usage() }
if command == "--version" || command == "version" {
    print("FanDeckCtl \(FanDeckConstants.version) (build \(FanDeckConstants.build))")
    exit(0)
}

if command == "probe" || command == "diagnose" {
    do {
        let smc = try SMControl()
        let fans = try smc.readAllFans()
        if wantsJSON {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? encoder.encode(fans), let text = String(data: data, encoding: .utf8) {
                print(text)
            }
        } else {
            print("AppleSMC: \(smc.fanCount) 个风扇（只读诊断）")
            for fan in fans {
                print(String(format: "风扇 %d: 实际 %.1f RPM · 目标 %.1f RPM · 模式 %d · 范围 %.1f–%.1f RPM",
                             fan.index, fan.actualRPM, fan.targetRPM, fan.mode, fan.minRPM, fan.maxRPM))
            }
            print("--- raw ---")
            print(smc.diagnosticText())
        }
        exit(0)
    } catch {
        fputs("FanDeckCtl: 无法访问 AppleSMC：\(error.localizedDescription)\n", stderr)
        exit(1)
    }
}

if command == "sensors" {
    do {
        let smc = try SMControl()
        let telemetry = FanTelemetryReader.read(using: smc)
        if wantsJSON {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? encoder.encode(telemetry), let text = String(data: data, encoding: .utf8) {
                print(text)
            }
        } else {
            print("FanDeck 传感器（只读）")
            print(telemetryLine(telemetry))
        }
        exit(0)
    } catch {
        fputs("FanDeckCtl: 无法访问 AppleSMC：\(error.localizedDescription)\n", stderr)
        exit(1)
    }
}

Task {
    do {
        switch command {
        case "status":
            let state = try await HelperClient.fetchState()
            printState(state, json: wantsJSON)
            exit(0)
        case "set", "reset":
            guard let raw = rest.first(where: { !$0.hasPrefix("--") }) ?? (command == "reset" ? "follow" : nil),
                  let preset = presetFromArgument(raw) else {
                fputs("FanDeckCtl: 请指定档位 follow | low | medium | high\n", stderr)
                exit(2)
            }
            var waitSeconds = 0
            if let index = rest.firstIndex(of: "--wait"), index + 1 < rest.count,
               let value = Int(rest[index + 1]) {
                waitSeconds = max(0, min(value, 60))
            }
            let state = try await HelperClient.setMode(preset)
            let targetText = preset == .follow
                ? "跟随系统"
                : "约 \(preset.speedText(rpm: state.targetRPM(for: preset))) RPM"
            if wantsJSON && waitSeconds == 0 {
                printState(state, json: true)
            } else if waitSeconds == 0 {
                print("已切换到 \(preset.title)（\(targetText)）")
                printState(state, json: false)
            } else {
                print("已下发 \(preset.title)（\(targetText)），观察 \(waitSeconds) 秒：")
                for second in 0...waitSeconds {
                    let latest = (try? await HelperClient.fetchState()) ?? state
                    let readings = latest.fans.map { String(format: "F%d=%.0f(mode=%d,target=%.0f)", $0.index, $0.actualRPM, $0.mode, $0.targetRPM) }.joined(separator: "  ")
                    if wantsJSON {
                        printState(latest, json: true)
                    } else {
                        print(String(format: "t=%2ds  %@", second, readings))
                    }
                    if second < waitSeconds {
                        try? await Task.sleep(nanoseconds: 1_000_000_000)
                    }
                }
            }
            exit(0)
        case "set-rpm":
            guard rest.count >= 2,
                  let preset = presetFromArgument(rest[0]), preset.isAdjustable,
                  let rpm = Int(rest[1]), rpm > 0 else {
                fputs("FanDeckCtl: 用法 fandeck set-rpm <low|medium|high> <RPM>\n", stderr)
                exit(2)
            }
            let state = try await HelperClient.setRPM(preset, rpm: rpm)
            if wantsJSON {
                printState(state, json: true)
            } else {
                let saved = state.targetRPM(for: preset) ?? rpm
                let active = state.selected == preset && !state.safetyOverride
                print("「\(preset.title)」已设为 \(FanPreset.formatRPM(saved)) RPM，\(active ? "已生效" : "已保存")")
                printState(state, json: false)
            }
            exit(0)
        default:
            usage()
        }
    } catch {
        fputs("FanDeckCtl: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}
dispatchMain()
