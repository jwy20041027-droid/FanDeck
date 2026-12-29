import Foundation

// MARK: - Product constants

public enum FanDeckConstants {
    public static let version = "1.1.0"
    public static let build = "2"
    public static let appBundleID = "com.fandeck.FanDeck"
    public static let helperBundleID = "com.fandeck.FanDeck.helper"
    public static let controlBundleID = "com.fandeck.FanDeck.control"
    public static let machServiceName = "com.fandeck.FanDeck.helper"

    public static let helperExecutablePath = "/Library/PrivilegedHelperTools/com.fandeck.FanDeck.helper"
    public static let launchDaemonPath = "/Library/LaunchDaemons/com.fandeck.FanDeck.helper.plist"
    public static let supportDirectory = "/Library/Application Support/FanDeck"
    public static let statePath = "/Library/Application Support/FanDeck/state.json"
    public static let logPath = "/Library/Application Support/FanDeck/helper.log"

    public static let widgetBundleID = "com.fandeck.FanDeck.widget"
    public static let loginAgentLabel = "com.fandeck.FanDeck.login"
}

// MARK: - Presets

/// The four fan presets. `follow` is the default and never writes to the SMC.
public enum FanPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case follow
    case low
    case medium
    case high

    public var id: String { rawValue }

    /// The three presets whose RPM can be customised by the user.
    public static let adjustableCases: [FanPreset] = [.low, .medium, .high]

    /// Default target fan speed in RPM. `nil` means "leave the fans to macOS".
    public var defaultRPM: Int? {
        switch self {
        case .follow: return nil
        case .low: return 2500
        case .medium: return 3500
        case .high: return 5500
        }
    }

    public var isAdjustable: Bool { defaultRPM != nil }

    /// Locale-independent grouping ("2,500"), used everywhere a target is shown.
    public static func formatRPM(_ rpm: Int) -> String {
        let digits = Array(String(abs(rpm)))
        var grouped = ""
        for (index, digit) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 { grouped.append(",") }
            grouped.append(digit)
        }
        return rpm < 0 ? "-" + grouped : grouped
    }

    public var number: Int {
        switch self {
        case .follow: return 1
        case .low: return 2
        case .medium: return 3
        case .high: return 4
        }
    }

    public var title: String {
        switch self {
        case .follow: return "跟随系统"
        case .low: return "低速"
        case .medium: return "中速"
        case .high: return "高速"
        }
    }

    /// Formatted RPM for the current target. `rpm` is ignored for `.follow`.
    public func speedText(rpm: Int?) -> String {
        switch self {
        case .follow: return "自动"
        default: return Self.formatRPM(rpm ?? defaultRPM ?? 0)
        }
    }

    public func rpmText(rpm: Int?) -> String {
        switch self {
        case .follow: return "跟随系统转速"
        default: return "约 \(speedText(rpm: rpm)) 转/分"
        }
    }

    public var detail: String {
        switch self {
        case .follow: return "默认档 · 不写入风扇"
        case .low: return " Quiet · 安静散热"
        case .medium: return "均衡散热"
        case .high: return "强劲散热"
        }
    }

    public func menuTitle(rpm: Int?) -> String {
        switch self {
        case .follow: return "跟随系统（默认）"
        case .low: return "\(speedText(rpm: rpm)) RPM · 低速"
        case .medium: return "\(speedText(rpm: rpm)) RPM · 中速"
        case .high: return "\(speedText(rpm: rpm)) RPM · 高速"
        }
    }

    public func controlTitle(rpm: Int?) -> String {
        switch self {
        case .follow: return "跟随系统"
        case .low: return "低速 \(speedText(rpm: rpm))"
        case .medium: return "中速 \(speedText(rpm: rpm))"
        case .high: return "高速 \(speedText(rpm: rpm))"
        }
    }

    public var symbolName: String {
        switch self {
        case .follow: return "arrow.triangle.2.circlepath"
        case .low: return "wind"
        case .medium: return "fanblades"
        case .high: return "fanblades.fill"
        }
    }
}

// MARK: - State exchanged over XPC

public struct FanReading: Codable, Sendable, Identifiable {
    public var index: Int
    public var actualRPM: Double
    public var targetRPM: Double
    public var mode: Int
    public var minRPM: Double
    public var maxRPM: Double

    public var id: Int { index }

    public init(index: Int, actualRPM: Double, targetRPM: Double, mode: Int, minRPM: Double, maxRPM: Double) {
        self.index = index
        self.actualRPM = actualRPM
        self.targetRPM = targetRPM
        self.mode = mode
        self.minRPM = minRPM
        self.maxRPM = maxRPM
    }
}

/// Optional hardware telemetry sampled from the SMC. Every field is optional
/// so a missing sensor on another Mac only hides that single tile.
public struct FanTelemetry: Codable, Sendable, Equatable {
    public var cpuTempC: Double?
    public var gpuTempC: Double?
    public var ssdTempC: Double?
    public var batteryTempC: Double?
    public var systemPowerW: Double?

    public init(cpuTempC: Double? = nil, gpuTempC: Double? = nil, ssdTempC: Double? = nil,
                batteryTempC: Double? = nil, systemPowerW: Double? = nil) {
        self.cpuTempC = cpuTempC
        self.gpuTempC = gpuTempC
        self.ssdTempC = ssdTempC
        self.batteryTempC = batteryTempC
        self.systemPowerW = systemPowerW
    }
}

public struct FanState: Codable, Sendable {
    public var selected: FanPreset
    public var helperVersion: String
    public var fans: [FanReading]
    public var safetyOverride: Bool
    public var safetyReason: String?
    /// User-defined RPM for `.low`, `.medium` and `.high`, keyed by raw value.
    /// Optional so state produced by FanDeck 1.0.0 still decodes cleanly.
    public var customRPMs: [String: Int]?
    public var telemetry: FanTelemetry?
    public var updatedAt: Date

    /// True when the selected preset is currently being enforced by the helper.
    public var isManual: Bool { selected != .follow && !safetyOverride }

    public var averageRPM: Double {
        guard !fans.isEmpty else { return 0 }
        return fans.reduce(0) { $0 + $1.actualRPM } / Double(fans.count)
    }

    public var roundedRPM: Int { Int(averageRPM.rounded()) }

    /// Effective target for a preset, falling back to its factory default.
    public func targetRPM(for preset: FanPreset) -> Int? {
        guard preset.isAdjustable else { return nil }
        return customRPMs?[preset.rawValue] ?? preset.defaultRPM
    }

    /// Hardware-safe RPM window shared by all detected fans.
    public var rpmRange: ClosedRange<Int>? {
        guard !fans.isEmpty else { return nil }
        let lower = fans.map(\.minRPM).filter { $0 > 0 }.max() ?? 0
        let upper = fans.map(\.maxRPM).filter { $0 > 0 }.min() ?? 0
        guard upper > lower else { return nil }
        return Int(lower.rounded(.up))...Int(upper.rounded(.down))
    }

    public init(selected: FanPreset, helperVersion: String, fans: [FanReading],
                safetyOverride: Bool = false, safetyReason: String? = nil,
                customRPMs: [String: Int]? = nil, telemetry: FanTelemetry? = nil,
                updatedAt: Date = Date()) {
        self.selected = selected
        self.helperVersion = helperVersion
        self.fans = fans
        self.safetyOverride = safetyOverride
        self.safetyReason = safetyReason
        self.customRPMs = customRPMs
        self.telemetry = telemetry
        self.updatedAt = updatedAt
    }
}

public struct HelperRequest: Codable, Sendable {
    public enum Action: String, Codable, Sendable {
        case ping
        case getState
        case setMode
        case setRPM
        case refresh
    }

    public var action: Action
    public var preset: FanPreset?
    public var rpm: Int?

    public init(action: Action, preset: FanPreset? = nil, rpm: Int? = nil) {
        self.action = action
        self.preset = preset
        self.rpm = rpm
    }
}

public struct HelperReply: Codable, Sendable {
    public var ok: Bool
    public var state: FanState?
    public var error: String?

    public init(ok: Bool, state: FanState? = nil, error: String? = nil) {
        self.ok = ok
        self.state = state
        self.error = error
    }
}
