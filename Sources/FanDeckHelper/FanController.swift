import Foundation
import FanDeckShared

/// Owns all fan state and SMC access. Every method must be called on `queue`.
final class FanController {
    let queue = DispatchQueue(label: "com.fandeck.FanDeck.helper.controller", qos: .userInitiated)

    private let smc: SMControl?
    private let smcError: String?
    private let persistenceLock = NSLock()
    private var selected: FanPreset
    private var safetyOverride: Bool
    private var safetyReason: String?
    private var customRPMs: [String: Int] = [:]
    private var cachedFans: [FanReading] = []
    private var cachedTelemetry: FanTelemetry?
    private var timer: DispatchSourceTimer?
    private var lastReadError: String?
    private var lastReadErrorLog: Date = .distantPast

    private struct Persisted: Codable {
        var selected: FanPreset
        var safetyOverride: Bool
        var safetyReason: String?
        var customRPMs: [String: Int]?
    }

    private struct ControllerError: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    // MARK: Lifecycle

    init() {
        // Load the persisted selection before touching the hardware.
        if let data = try? Data(contentsOf: URL(fileURLWithPath: FanDeckConstants.statePath)),
           let stored = try? JSONDecoder().decode(Persisted.self, from: data) {
            selected = stored.selected
            safetyOverride = stored.safetyOverride
            safetyReason = stored.safetyReason
            customRPMs = (stored.customRPMs ?? [:]).filter {
                FanPreset(rawValue: $0.key)?.isAdjustable == true && $0.value > 0
            }
        } else {
            selected = .follow
            safetyOverride = false
            safetyReason = nil
            customRPMs = [:]
        }

        var opened: SMControl?
        var openError: String?
        do {
            opened = try SMControl()
        } catch {
            openError = error.localizedDescription
        }
        smc = opened
        smcError = openError

        if let opened {
            Log.info("FanDeckHelper \(FanDeckConstants.version) started · \(opened.fanCount) fan(s) · persisted preset=\(selected.rawValue), safetyOverride=\(safetyOverride)")
            refreshLocked()
            if selected != .follow && !safetyOverride {
                do {
                    try applyManualLocked(selected)
                    Log.info("re-applied persisted preset \(selected.rawValue) after daemon start")
                } catch {
                    Log.info("failed to re-apply persisted preset: \(error.localizedDescription); reverting to automatic")
                    _ = try? setAutomaticOnAllLocked()
                    selected = .follow
                    safetyOverride = false
                    safetyReason = nil
                    persistLocked()
                    refreshLocked()
                }
            }
        } else {
            Log.info("FanDeckHelper \(FanDeckConstants.version) started without SMC access: \(openError ?? "unknown")")
        }

        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now() + 1.0, repeating: 1.0, leeway: .milliseconds(150))
        source.setEventHandler { [weak self] in
            self?.tickLocked()
        }
        source.resume()
        timer = source
    }

    // MARK: XPC entry point

    func handle(_ request: HelperRequest, completion: @escaping (HelperReply) -> Void) {
        queue.async {
            let reply = self.processLocked(request)
            completion(reply)
        }
    }

    private func processLocked(_ request: HelperRequest) -> HelperReply {
        switch request.action {
        case .ping:
            return HelperReply(ok: true, state: nil, error: nil)
        case .getState, .refresh:
            guard smc != nil else {
                return HelperReply(ok: false, state: nil, error: smcError ?? "无法访问 AppleSMC")
            }
            refreshLocked()
            if let lastReadError {
                return HelperReply(ok: false, state: snapshotLocked(), error: lastReadError)
            }
            return HelperReply(ok: true, state: snapshotLocked(), error: nil)
        case .setMode:
            guard let preset = request.preset else {
                return HelperReply(ok: false, state: snapshotLocked(), error: "缺少档位参数")
            }
            guard smc != nil else {
                return HelperReply(ok: false, state: nil, error: smcError ?? "无法访问 AppleSMC")
            }
            do {
                let state = try setModeLocked(preset)
                return HelperReply(ok: true, state: state, error: nil)
            } catch {
                return HelperReply(ok: false, state: snapshotLocked(), error: error.localizedDescription)
            }
        case .setRPM:
            guard let preset = request.preset, preset.isAdjustable else {
                return HelperReply(ok: false, state: snapshotLocked(), error: "只有低速、中速、高速支持自定义 RPM")
            }
            guard let rpm = request.rpm else {
                return HelperReply(ok: false, state: snapshotLocked(), error: "缺少 RPM 参数")
            }
            guard smc != nil else {
                return HelperReply(ok: false, state: nil, error: smcError ?? "无法访问 AppleSMC")
            }
            do {
                let state = try setRPMLocked(preset, rpm: rpm)
                return HelperReply(ok: true, state: state, error: nil)
            } catch {
                return HelperReply(ok: false, state: snapshotLocked(), error: error.localizedDescription)
            }
        }
    }

    // MARK: State changes

    private func setModeLocked(_ preset: FanPreset) throws -> FanState {
        guard smc != nil else { throw ControllerError(smcError ?? "无法访问 AppleSMC") }
        refreshLocked()

        if preset == .follow {
            try setAutomaticOnAllLocked()
            selected = .follow
            safetyOverride = false
            safetyReason = nil
            persistLocked()
            refreshLocked()
            Log.info("preset -> follow (automatic); no target RPM is written in this mode")
            return snapshotLocked()
        }

        do {
            try applyManualLocked(preset)
        } catch {
            Log.info("setMode(\(preset.rawValue)) failed: \(error.localizedDescription); rolling back to automatic")
            _ = try? setAutomaticOnAllLocked()
            selected = .follow
            safetyOverride = false
            safetyReason = nil
            persistLocked()
            refreshLocked()
            throw ControllerError("切换档位失败，已恢复跟随系统：\(error.localizedDescription)")
        }

        selected = preset
        safetyOverride = false
        safetyReason = nil
        persistLocked()
        refreshLocked()
        Log.info("preset -> \(preset.rawValue) (target \(targetRPM(for: preset) ?? 0) RPM per fan)")
        return snapshotLocked()
    }

    /// Saves a custom RPM for one of the three manual presets. If that preset
    /// is active, the new speed is applied immediately (with the usual
    /// rollback-to-automatic safety net if the SMC write fails).
    private func setRPMLocked(_ preset: FanPreset, rpm: Int) throws -> FanState {
        guard smc != nil else { throw ControllerError(smcError ?? "无法访问 AppleSMC") }
        refreshLocked()
        let range = rpmLimitsLocked()
        let clamped = min(max(rpm, range.lowerBound), range.upperBound)
        let previous = customRPMs[preset.rawValue]
        customRPMs[preset.rawValue] = clamped

        if selected == preset && !safetyOverride {
            do {
                try applyManualLocked(preset)
            } catch {
                if let previous {
                    customRPMs[preset.rawValue] = previous
                } else {
                    customRPMs.removeValue(forKey: preset.rawValue)
                }
                Log.info("setRPM(\(preset.rawValue), \(clamped)) failed: \(error.localizedDescription); rolling back to automatic")
                _ = try? setAutomaticOnAllLocked()
                selected = .follow
                safetyOverride = false
                safetyReason = nil
                persistLocked()
                refreshLocked()
                throw ControllerError("应用自定义转速失败，已恢复跟随系统：\(error.localizedDescription)")
            }
        }

        persistLocked()
        refreshLocked()
        let applied = selected == preset && !safetyOverride
        Log.info("custom RPM for \(preset.rawValue) -> \(clamped) (allowed \(range.lowerBound)-\(range.upperBound))\(applied ? ", applied" : ", saved")")
        return snapshotLocked()
    }

    /// Resolved target for a preset: the saved custom RPM or its factory default.
    private func targetRPM(for preset: FanPreset) -> Int? {
        guard let fallback = preset.defaultRPM else { return nil }
        return customRPMs[preset.rawValue] ?? fallback
    }

    /// Hardware-safe window, derived from the minimum and maximum of every fan.
    private func rpmLimitsLocked() -> ClosedRange<Int> {
        let lower = cachedFans.map(\.minRPM).filter { $0 > 0 }.max() ?? 0
        let upper = cachedFans.map(\.maxRPM).filter { $0 > 0 }.min() ?? 0
        let lo = max(500, Int(lower.rounded(.up)))
        let hi = upper > 0 ? Int(upper.rounded(.down)) : 6800
        return lo...max(lo, hi)
    }

    private func applyManualLocked(_ preset: FanPreset) throws {
        guard let smc, let target = targetRPM(for: preset) else {
            throw ControllerError("无效的档位")
        }
        let fans = try smc.readAllFans()
        guard !fans.isEmpty else { throw ControllerError("没有检测到可控风扇") }
        // Validate with a full read before changing any mode register.
        for fan in fans {
            let desired = Float(clampRPM(Double(target), fan: fan))
            try smc.setManual(index: fan.index, rpm: desired)
        }
    }

    private func setAutomaticOnAllLocked() throws {
        guard let smc else { throw ControllerError(smcError ?? "无法访问 AppleSMC") }
        var firstError: Error?
        for index in 0..<smc.fanCount {
            do {
                try smc.setAutomatic(index: index)
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        if let firstError { throw firstError }
    }

    // MARK: Periodic refresh, enforcement and safety

    private func tickLocked() {
        guard smc != nil else { return }
        refreshLocked()
        guard selected != .follow, !safetyOverride, let smc, let target = targetRPM(for: selected) else { return }

        // Safety guard: release control if a fan spins far beyond both the
        // requested target and its own hardware maximum. Using the hardware
        // ceiling here keeps custom targets up to the fan's real max usable.
        if let peak = cachedFans.map(\.actualRPM).max() {
            let hardwareCeiling = cachedFans.map(\.maxRPM).max() ?? Double(target)
            let allowedPeak = max(Double(target), hardwareCeiling) + 200
            if peak > allowedPeak {
                tripSafetyLocked(reason: "检测到风扇转速异常偏高（\(Int(peak.rounded())) RPM），已自动恢复跟随系统")
                return
            }
        }

        // Re-assert the target if the SMC was reset or adjusted by the system.
        for fan in cachedFans {
            let desired = Float(clampRPM(Double(target), fan: fan))
            let modeIsManual = fan.mode == 1
            let targetMatches = abs(fan.targetRPM - Double(desired)) < 30
            if !modeIsManual || !targetMatches {
                do {
                    try smc.setManual(index: fan.index, rpm: desired)
                    Log.info("re-asserted fan \(fan.index) target \(Int(desired)) RPM (mode=\(fan.mode), tg=\(Int(fan.targetRPM)))")
                } catch {
                    logReadOrWriteFailure("re-assert fan \(fan.index): \(error.localizedDescription)")
                }
            }
        }
    }

    private func tripSafetyLocked(reason: String) {
        Log.info("SAFETY: \(reason)")
        _ = try? setAutomaticOnAllLocked()
        selected = .follow
        safetyOverride = true
        safetyReason = reason
        persistLocked()
        refreshLocked()
    }

    private func refreshLocked() {
        guard let smc else { return }
        do {
            let fans = try smc.readAllFans()
            cachedFans = fans
            cachedTelemetry = FanTelemetryReader.read(using: smc)
            lastReadError = nil
        } catch {
            let message = "读取风扇转速失败：\(error.localizedDescription)"
            let now = Date()
            if lastReadError == nil || now.timeIntervalSince(lastReadErrorLog) > 30 {
                lastReadErrorLog = now
                Log.info(message)
            }
            lastReadError = message
        }
    }

    private func logReadOrWriteFailure(_ message: String) {
        let now = Date()
        if now.timeIntervalSince(lastReadErrorLog) > 30 {
            lastReadErrorLog = now
            Log.info("SMC warning: \(message)")
        }
    }

    // MARK: Snapshot and persistence

    private func snapshotLocked() -> FanState {
        FanState(selected: selected, helperVersion: FanDeckConstants.version, fans: cachedFans,
                 safetyOverride: safetyOverride, safetyReason: safetyReason,
                 customRPMs: customRPMs, telemetry: cachedTelemetry, updatedAt: Date())
    }

    private func persistLocked() {
        let stored = Persisted(selected: selected, safetyOverride: safetyOverride,
                               safetyReason: safetyReason, customRPMs: customRPMs)
        guard let data = try? JSONEncoder().encode(stored) else { return }
        let fm = FileManager.default
        let url = URL(fileURLWithPath: FanDeckConstants.statePath)
        do {
            if !fm.fileExists(atPath: FanDeckConstants.supportDirectory) {
                try fm.createDirectory(atPath: FanDeckConstants.supportDirectory, withIntermediateDirectories: true)
                chmod(FanDeckConstants.supportDirectory, 0o755)
            }
            let staged = url.appendingPathExtension("tmp")
            try data.write(to: staged, options: .atomic)
            chown(staged.path, 0, 0)
            chmod(staged.path, 0o644)
            _ = try fm.replaceItemAt(url, withItemAt: staged)
            chown(url.path, 0, 0)
            chmod(url.path, 0o644)
        } catch {
            Log.info("failed to persist state: \(error.localizedDescription)")
        }
    }

    private func clampRPM(_ rpm: Double, fan: FanReading) -> Double {
        let lower = fan.minRPM > 0 ? fan.minRPM : 0
        let upper = fan.maxRPM > 0 ? fan.maxRPM : rpm
        return min(max(rpm, lower), upper)
    }
}

enum Log {
    private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func info(_ message: String) {
        let line = "[\(formatter.string(from: Date()))] \(message)\n"
        if let data = line.data(using: .utf8) {
            FileHandle.standardError.write(data)
        }
    }
}
