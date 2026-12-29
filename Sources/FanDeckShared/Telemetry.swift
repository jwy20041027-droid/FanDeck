import Foundation

/// Reads the temperatures and board power shown on the main telemetry card.
///
/// The primary keys below were probed on this Mac (Apple Silicon, AppleSMC):
///   CPU   TCMz    GPU   TRDX    SSD   TH0x / TH0a / TH0b
///   Battery TB0T  Power PSTR (whole-machine board power)
/// Fallback keys cover Macs whose SMC exposes a slightly different set. A key
/// that is missing or out of range simply yields nil for that one tile.
public enum FanTelemetryReader {
    private static let cpuKeys = ["TCMz", "Tp1C"]
    private static let gpuKeys = ["TRDX", "Tg0j", "Tg0X"]
    private static let ssdKeys = ["TH0x", "TH0a", "TH0b"]
    private static let batteryKeys = ["TB0T", "TB1T", "TB2T"]
    private static let powerKeys = ["PSTR", "PDTR", "PPBR"]

    public static func read(using smc: SMControl) -> FanTelemetry {
        let ssdTemperatures = ssdKeys.compactMap { validTemperature(key: $0, smc: smc) }
        return FanTelemetry(
            cpuTempC: firstTemperature(cpuKeys, smc: smc),
            gpuTempC: firstTemperature(gpuKeys, smc: smc),
            ssdTempC: ssdTemperatures.max(),
            batteryTempC: firstTemperature(batteryKeys, smc: smc),
            systemPowerW: firstPower(powerKeys, smc: smc)
        )
    }

    private static func firstTemperature(_ keys: [String], smc: SMControl) -> Double? {
        for key in keys {
            if let value = validTemperature(key: key, smc: smc) { return value }
        }
        return nil
    }

    private static func validTemperature(key: String, smc: SMControl) -> Double? {
        guard let value = try? smc.readFloat(key), value.isFinite, value > -20, value < 130 else {
            return nil
        }
        return value
    }

    private static func firstPower(_ keys: [String], smc: SMControl) -> Double? {
        for key in keys {
            if let value = try? smc.readFloat(key), value.isFinite, value > 0.05, value < 600 {
                return value
            }
        }
        return nil
    }
}
