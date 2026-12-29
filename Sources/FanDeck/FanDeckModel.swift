import AppKit
import Combine
import FanDeckShared
import SwiftUI
import WidgetKit

@MainActor
final class FanDeckModel: ObservableObject {
    // Live helper state
    @Published private(set) var state: FanState?
    @Published private(set) var helperOnline = false
    @Published private(set) var busyPreset: FanPreset?
    @Published private(set) var pendingPreset: FanPreset?
    @Published private(set) var cachedPreset: FanPreset
    @Published private(set) var hasConnectedOnce = false
    @Published private(set) var savingRPMPreset: FanPreset?

    // UI state
    @Published var actionError: String?
    @Published var notice: String?
    @Published var installing = false
    @Published var installStatus: String?
    @Published var installError: String?
    @Published var showControlGuide = false
    @Published var showUninstallConfirm = false

    private var pollTask: Task<Void, Never>?
    private var noticeTask: Task<Void, Never>?
    private var queuedExternalPreset: FanPreset?
    private static let cachedPresetKey = "FanDeck.lastPreset"
    private static let shortcutFiles: [FanPreset: String] = [
        .follow: "FanDeck 跟随系统.shortcut",
        .low: "FanDeck 低速.shortcut",
        .medium: "FanDeck 中速.shortcut",
        .high: "FanDeck 高速.shortcut"
    ]

    init() {
        let raw = UserDefaults.standard.string(forKey: Self.cachedPresetKey)
        cachedPreset = raw.flatMap(FanPreset.init(rawValue:)) ?? .follow
    }

    deinit {
        pollTask?.cancel()
        noticeTask?.cancel()
    }

    // MARK: - Derived display values

    var displayedPreset: FanPreset {
        pendingPreset ?? state?.selected ?? (helperOnline ? cachedPreset : .follow)
    }

    var averageRPM: Int { state?.roundedRPM ?? 0 }
    var fans: [FanReading] { state?.fans ?? [] }
    var safetyOverride: Bool { state?.safetyOverride ?? false }
    var isTargeted: Bool { helperOnline && (state?.isManual ?? false) }
    var isSwitching: Bool { busyPreset != nil || pendingPreset != nil || savingRPMPreset != nil }

    // MARK: Custom RPM per preset

    /// Effective RPM for a preset (saved custom value, or its factory default).
    func rpm(for preset: FanPreset) -> Int? {
        guard preset.isAdjustable else { return nil }
        return state?.targetRPM(for: preset) ?? preset.defaultRPM
    }

    func speedText(for preset: FanPreset) -> String {
        preset.speedText(rpm: rpm(for: preset))
    }

    func rpmText(for preset: FanPreset) -> String {
        preset.rpmText(rpm: rpm(for: preset))
    }

    func isCustomized(_ preset: FanPreset) -> Bool {
        preset.isAdjustable && rpm(for: preset) != preset.defaultRPM
    }

    var rpmRange: ClosedRange<Int> {
        state?.rpmRange ?? 500...6800
    }

    // MARK: Telemetry (temperatures & board power)

    var telemetry: FanTelemetry? { state?.telemetry }

    private func temperatureText(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return String(format: "%.1f°C", value)
    }

    private func powerText(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return String(format: "%.1f W", value)
    }

    var cpuTempText: String { temperatureText(telemetry?.cpuTempC) }
    var gpuTempText: String { temperatureText(telemetry?.gpuTempC) }
    var ssdTempText: String { temperatureText(telemetry?.ssdTempC) }
    var batteryTempText: String { temperatureText(telemetry?.batteryTempC) }
    var systemPowerText: String { powerText(telemetry?.systemPowerW) }

    /// A fan can be in SMC mode 1 because FanDeck is driving it, or because
    /// another utility is driving it. Keep those two cases visibly distinct.
    func fanStatusText(for fan: FanReading) -> String {
        if safetyOverride { return "保护回退" }
        if fan.mode == 0 { return "系统自动" }
        return displayedPreset == .follow ? "外部控制" : "手动定速"
    }

    var helperNeedsUpdate: Bool {
        guard helperOnline, let state else { return false }
        return state.helperVersion != FanDeckConstants.version
    }

    var menuBarSymbol: String {
        guard helperOnline else { return "fanblades" }
        switch displayedPreset {
        case .follow: return "fanblades"
        case .low: return "wind"
        case .medium: return "fanblades"
        case .high: return "fanblades.fill"
        }
    }

    var statusPillText: String {
        if !helperOnline { return "助手未启用" }
        if safetyOverride { return "安全保护中" }
        if helperNeedsUpdate { return "助手可更新" }
        return "常驻助手在线"
    }

    var statusPillTint: Color {
        if !helperOnline { return Theme.amber }
        if safetyOverride { return Theme.amber }
        if helperNeedsUpdate { return Theme.sky }
        return Theme.success
    }

    var modeTitle: String {
        if !helperOnline { return "等待启用" }
        if safetyOverride { return "系统保护中" }
        return displayedPreset == .follow ? "跟随系统" : "\(displayedPreset.title)定速"
    }

    var modeSubtitle: String {
        if !helperOnline { return "只需一次授权，即可开始调速" }
        if safetyOverride { return "检测到异常已临时恢复系统自动控制，可重新选择档位" }
        switch displayedPreset {
        case .follow: return "不写入风扇，由 macOS 自动调节"
        case .low: return "安静散热 · 目标约 \(speedText(for: displayedPreset)) RPM"
        case .medium: return "均衡散热 · 目标约 \(speedText(for: displayedPreset)) RPM"
        case .high: return "强劲散热 · 目标约 \(speedText(for: displayedPreset)) RPM"
        }
    }

    var targetSummary: String {
        guard helperOnline, let state else { return "等待助手" }
        if state.safetyOverride { return "自动保护" }
        if state.selected == .follow { return "系统自动" }
        return "约 \(state.selected.speedText(rpm: state.targetRPM(for: state.selected))) RPM"
    }

    var helperDescription: String {
        guard helperOnline, let state else { return "尚未连接" }
        return "常驻助手 v\(state.helperVersion) · 已授权"
    }

    // MARK: - Polling

    func start() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshOnce()
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
        }
    }

    func manualRefresh() async {
        await refreshOnce()
        if helperOnline {
            flash("已刷新实时转速")
        } else {
            flash("常驻助手尚未启用")
        }
    }

    func refreshOnce() async {
        do {
            let fresh = try await HelperClient.fetchState(timeout: 1.5)
            let wasOnline = helperOnline
            let wasConnectedBefore = hasConnectedOnce
            apply(fresh)
            if !wasOnline && wasConnectedBefore && !installing && busyPreset == nil {
                flash("常驻助手已重新连接")
            }
        } catch let error as HelperClientError {
            switch error {
            case .unavailable:
                helperOnline = false
            case .rejected(let message):
                if actionError == nil { actionError = message }
            case .invalidResponse:
                helperOnline = false
            }
        } catch {
            helperOnline = false
        }
        drainQueuedExternalPreset()
    }

    private func apply(_ fresh: FanState) {
        let wasOnline = helperOnline
        state = fresh
        helperOnline = true
        hasConnectedOnce = true
        cachedPreset = fresh.selected
        UserDefaults.standard.set(fresh.selected.rawValue, forKey: Self.cachedPresetKey)
        if pendingPreset == fresh.selected {
            pendingPreset = nil
        }
        if !wasOnline {
            installError = nil
        }
    }

    // MARK: - Preset switching

    func select(_ preset: FanPreset) {
        guard helperOnline else {
            flash("请先完成一次授权，启用常驻助手")
            return
        }
        guard busyPreset == nil, pendingPreset == nil, savingRPMPreset == nil else { return }

        if preset == displayedPreset && !safetyOverride {
            let current = preset == .follow ? "跟随系统" : "\(preset.title) · 约 \(speedText(for: preset)) RPM"
            flash("当前已是\(current)")
            return
        }

        busyPreset = preset
        pendingPreset = preset
        actionError = nil

        Task {
            do {
                let fresh = try await HelperClient.setMode(preset, timeout: 8.0)
                apply(fresh)
                pendingPreset = nil
                busyPreset = nil
                let message: String
                if fresh.safetyOverride {
                    message = fresh.safetyReason ?? "检测到异常转速，已恢复系统控制"
                } else if preset == .follow {
                    message = "已恢复系统自动控制"
                } else {
                    message = "已切换到\(preset.title) · 目标约 \(preset.speedText(rpm: fresh.targetRPM(for: preset))) RPM"
                }
                flash(message)
                ControlCenter.shared.reloadAllControls()
                drainQueuedExternalPreset()
            } catch {
                pendingPreset = nil
                busyPreset = nil
                queuedExternalPreset = nil
                if let clientError = error as? HelperClientError,
                   case .unavailable = clientError {
                    helperOnline = false
                }
                actionError = error.localizedDescription
                if helperOnline {
                    await refreshOnce()
                }
            }
        }
    }

    /// Saves a custom RPM for one of the three adjustable presets. If it is the
    /// active preset, the helper applies it immediately, with rollback safety.
    func updateRPM(for preset: FanPreset, rpm: Int) {
        guard preset.isAdjustable else { return }
        guard helperOnline else {
            flash("请先完成一次授权，启用常驻助手")
            return
        }
        guard !installing else {
            flash("常驻助手正在处理中，请稍候")
            return
        }
        guard !helperNeedsUpdate else {
            flash("请先更新常驻助手，以启用自定义转速")
            return
        }
        guard busyPreset == nil, pendingPreset == nil, savingRPMPreset == nil else { return }

        savingRPMPreset = preset
        actionError = nil

        Task {
            do {
                let fresh = try await HelperClient.setRPM(preset, rpm: rpm, timeout: 8.0)
                apply(fresh)
                savingRPMPreset = nil
                let saved = fresh.targetRPM(for: preset) ?? rpm
                if fresh.selected == preset && !fresh.safetyOverride {
                    flash("「\(preset.title)」已设为 \(preset.speedText(rpm: saved)) RPM，立即生效")
                } else {
                    flash("「\(preset.title)」已保存为 \(preset.speedText(rpm: saved)) RPM")
                }
                ControlCenter.shared.reloadAllControls()
                drainQueuedExternalPreset()
            } catch {
                savingRPMPreset = nil
                if let clientError = error as? HelperClientError,
                   case .unavailable = clientError {
                    helperOnline = false
                }
                actionError = error.localizedDescription
                if helperOnline {
                    await refreshOnce()
                }
                drainQueuedExternalPreset()
            }
        }
    }

    // MARK: - One-time privileged installation

    func installHelper() {
        guard !installing else { return }
        let updateInPlace = helperNeedsUpdate
        installing = true
        installError = nil
        actionError = nil
        installStatus = "正在请求管理员授权并安装常驻助手…"
        NSApp.activate(ignoringOtherApps: true)

        Task {
            let result = await AdminInstaller.install()
            switch result {
            case .failure(let error):
                installing = false
                installStatus = nil
                installError = error.localizedDescription
            case .success:
                installStatus = "授权成功，正在连接常驻助手…"
                var freshState: FanState?
                for _ in 0..<24 {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    if let fresh = try? await HelperClient.fetchState(timeout: 1.0) {
                        freshState = fresh
                        break
                    }
                }
                installing = false
                installStatus = nil
                if let freshState {
                    apply(freshState)
                    flash(updateInPlace ? "常驻助手已更新，现有档位保持不变" : "常驻助手已启用，之后切换无需再次授权")
                    ControlCenter.shared.reloadAllControls()
                    drainQueuedExternalPreset()
                } else {
                    installError = "常驻助手已安装，但连接超时。请稍候点击刷新，或查看 helper.log。"
                    await refreshOnce()
                }
            }
        }
    }

    func uninstallHelper() {
        guard !installing else { return }
        installing = true
        installError = nil
        actionError = nil
        installStatus = "正在卸载常驻助手并恢复系统自动控制…"
        NSApp.activate(ignoringOtherApps: true)

        Task {
            let result = await AdminInstaller.uninstall()
            installing = false
            installStatus = nil
            showUninstallConfirm = false
            switch result {
            case .failure(let error):
                let message = error.localizedDescription
                if message.contains("取消") {
                    flash(message)
                } else {
                    installError = message
                }
            case .success:
                state = nil
                helperOnline = false
                pendingPreset = nil
                busyPreset = nil
                queuedExternalPreset = nil
                hasConnectedOnce = false
                cachedPreset = .follow
                UserDefaults.standard.removeObject(forKey: Self.cachedPresetKey)
                flash("常驻助手已卸载，风扇已恢复跟随系统")
                ControlCenter.shared.reloadAllControls()
            }
        }
    }

    // MARK: - Misc

    // MARK: Control Center (Shortcuts) & URL scheme

    /// Entry point for `fandeck://follow|low|medium|high`, opened by the
    /// Shortcuts controls placed in Control Center or the menu bar.
    func openExternalPreset(_ preset: FanPreset) {
        guard !installing else {
            queuedExternalPreset = preset
            return
        }
        guard helperOnline else {
            queuedExternalPreset = preset
            Task {
                await refreshOnce()
                guard !helperOnline, queuedExternalPreset == preset else { return }
                queuedExternalPreset = nil
                flash("请先打开 FanDeck 完成一次授权，启用常驻助手")
                NSApp.activate(ignoringOtherApps: true)
            }
            return
        }
        guard busyPreset == nil, pendingPreset == nil, savingRPMPreset == nil else {
            queuedExternalPreset = preset
            return
        }
        select(preset)
    }

    private func drainQueuedExternalPreset() {
        guard let preset = queuedExternalPreset,
              !installing, helperOnline,
              busyPreset == nil, pendingPreset == nil, savingRPMPreset == nil else { return }
        queuedExternalPreset = nil
        select(preset)
    }

    /// Hands a signed `.shortcut` bundled in Resources/Shortcuts to Shortcuts.app.
    /// Shortcuts shows its standard “Add Shortcut” confirmation once.
    func importShortcut(for preset: FanPreset) {
        guard let fileName = Self.shortcutFiles[preset],
              let folder = Bundle.main.resourceURL?.appendingPathComponent("Shortcuts", isDirectory: true) else {
            flash("找不到内置快捷指令，请重新构建 FanDeck")
            return
        }
        let url = folder.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            flash("找不到内置快捷指令：\(fileName)")
            return
        }
        NSWorkspace.shared.open(url)
    }

    func openShortcutsApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.shortcuts") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func openControlCenterSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func dismissActionError() {
        actionError = nil
    }

    func dismissNotice() {
        noticeTask?.cancel()
        notice = nil
    }

    func flash(_ message: String) {
        notice = message
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_400_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if self?.notice == message { self?.notice = nil }
            }
        }
    }
}
