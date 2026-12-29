import Foundation
import IOKit

/// Minimal, dependency-free AppleSMC client for the fan keys exposed by the
/// Apple Silicon SMC. The 80-byte parameter block is encoded explicitly,
/// avoiding any dependence on Swift's structure layout.
public final class SMControl {
    public struct SMCError: LocalizedError, Sendable {
        public let operation: String
        public let code: Int32
        public let smcResult: UInt8?
        public let euid: UInt32

        public var errorDescription: String? {
            var text = "SMC \(operation) 失败（kr=0x\(String(UInt32(bitPattern: code), radix: 16))"
            if let smcResult { text += "，result=\(smcResult)" }
            text += "，euid=\(euid)）"
            return text
        }
    }

    private static let paramSize = 80
    private static let offsetDataSize = 28
    private static let offsetDataType = 32
    private static let offsetResult = 40
    private static let offsetData8 = 42
    private static let offsetData32 = 44
    private static let offsetBytes = 48

    private var connection: io_connect_t = 0
    public private(set) var fanCount: Int = 0

    public init() throws {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else {
            throw SMCError(operation: "open AppleSMC service", code: -1, smcResult: nil, euid: geteuid())
        }
        defer { IOObjectRelease(service) }
        var conn: io_connect_t = 0
        let kr = IOServiceOpen(service, mach_task_self_, 0, &conn)
        guard kr == KERN_SUCCESS else {
            throw SMCError(operation: "IOServiceOpen", code: kr, smcResult: nil, euid: geteuid())
        }
        connection = conn
        let count = try readUInt8("FNum")
        guard count > 0 && count <= 16 else {
            throw SMCError(operation: "read fan count (FNum=\(count))", code: -2, smcResult: nil, euid: geteuid())
        }
        fanCount = Int(count)
    }

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    // MARK: Low-level SMC transport

    private static func putKey(_ key: String, into block: inout [UInt8]) {
        // AppleSMC carries the four-character key as a big-endian UInt32, so
        // the in-memory byte order of the 80-byte parameter block is reversed.
        // (Verified against the working ctypes probe: F0Ac -> 63 41 30 46.)
        let bytes = Array(key.utf8.prefix(4).reversed())
        for (i, b) in bytes.enumerated() { block[i] = b }
    }

    private static func putUInt32(_ value: UInt32, into block: inout [UInt8], at offset: Int) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { raw in
            for i in 0..<4 { block[offset + i] = raw[i] }
        }
    }

    private static func uint32(_ block: [UInt8], at offset: Int) -> UInt32 {
        UInt32(block[offset]) | (UInt32(block[offset + 1]) << 8)
            | (UInt32(block[offset + 2]) << 16) | (UInt32(block[offset + 3]) << 24)
    }

    private func call(_ input: inout [UInt8]) throws -> [UInt8] {
        var output = [UInt8](repeating: 0, count: Self.paramSize)
        var outputSize = Self.paramSize
        let kr: kern_return_t = input.withUnsafeBytes { inRaw in
            output.withUnsafeMutableBytes { outRaw in
                IOConnectCallStructMethod(connection, 2, inRaw.baseAddress, Self.paramSize,
                                          outRaw.baseAddress, &outputSize)
            }
        }
        guard kr == KERN_SUCCESS else {
            throw SMCError(operation: "IOConnectCallStructMethod", code: kr, smcResult: nil, euid: geteuid())
        }
        guard output[Self.offsetResult] == 0 else {
            throw SMCError(operation: "SMC key operation", code: kr, smcResult: output[Self.offsetResult], euid: geteuid())
        }
        return output
    }

    private func keyInfo(_ key: String) throws -> (size: Int, type: String) {
        var input = [UInt8](repeating: 0, count: Self.paramSize)
        Self.putKey(key, into: &input)
        input[Self.offsetData8] = 9
        let output = try call(&input)
        let size = Int(Self.uint32(output, at: Self.offsetDataSize))
        let type = String(bytes: output[Self.offsetDataType..<(Self.offsetDataType + 4)], encoding: .ascii) ?? "????"
        return (size, type)
    }

    public func readRaw(_ key: String) throws -> [UInt8] {
        let info = try keyInfo(key)
        guard info.size > 0 && info.size <= 32 else {
            throw SMCError(operation: "key \(key) has invalid size \(info.size)", code: -3, smcResult: nil, euid: geteuid())
        }
        var input = [UInt8](repeating: 0, count: Self.paramSize)
        Self.putKey(key, into: &input)
        Self.putUInt32(UInt32(info.size), into: &input, at: Self.offsetDataSize)
        input[Self.offsetData8] = 5
        let output = try call(&input)
        return Array(output[Self.offsetBytes..<(Self.offsetBytes + info.size)])
    }

    public func writeRaw(_ key: String, bytes: [UInt8]) throws {
        let info = try keyInfo(key)
        guard bytes.count == info.size, bytes.count > 0, bytes.count <= 32 else {
            throw SMCError(operation: "key \(key) size mismatch (wanted \(info.size), got \(bytes.count))", code: -4, smcResult: nil, euid: geteuid())
        }
        var input = [UInt8](repeating: 0, count: Self.paramSize)
        Self.putKey(key, into: &input)
        Self.putUInt32(UInt32(bytes.count), into: &input, at: Self.offsetDataSize)
        input[Self.offsetData8] = 6
        for (i, b) in bytes.enumerated() { input[Self.offsetBytes + i] = b }
        _ = try call(&input)
    }

    // MARK: Typed helpers

    public func readUInt8(_ key: String) throws -> UInt8 {
        let raw = try readRaw(key)
        guard let first = raw.first else {
            throw SMCError(operation: "empty read for \(key)", code: -5, smcResult: nil, euid: geteuid())
        }
        return first
    }

    public func writeUInt8(_ key: String, _ value: UInt8) throws {
        try writeRaw(key, bytes: [value])
    }

    public func readFloat(_ key: String) throws -> Double {
        let raw = try readRaw(key)
        guard raw.count == 4 else {
            throw SMCError(operation: "float key \(key) has size \(raw.count)", code: -6, smcResult: nil, euid: geteuid())
        }
        let bits = UInt32(raw[0]) | (UInt32(raw[1]) << 8) | (UInt32(raw[2]) << 16) | (UInt32(raw[3]) << 24)
        return Double(Float(bitPattern: bits))
    }

    public func writeFloat(_ key: String, _ value: Float) throws {
        let bits = value.bitPattern.littleEndian
        let raw: [UInt8] = [UInt8(bits & 0xff), UInt8((bits >> 8) & 0xff),
                            UInt8((bits >> 16) & 0xff), UInt8((bits >> 24) & 0xff)]
        try writeRaw(key, bytes: raw)
    }

    // MARK: Fan-specific access

    public func readFan(index: Int) throws -> FanReading {
        let prefix = "F\(index)"
        let actual = try readFloat(prefix + "Ac")
        let target = try readFloat(prefix + "Tg")
        let mode = Int(try readUInt8(prefix + "Md"))
        let minimum = try readFloat(prefix + "Mn")
        let maximum = try readFloat(prefix + "Mx")
        return FanReading(index: index, actualRPM: actual, targetRPM: target, mode: mode,
                          minRPM: minimum, maxRPM: maximum)
    }

    public func readAllFans() throws -> [FanReading] {
        try (0..<fanCount).map { try readFan(index: $0) }
    }

    public func setManual(index: Int, rpm: Float) throws {
        let prefix = "F\(index)"
        try writeUInt8(prefix + "Md", 1)
        try writeFloat(prefix + "Tg", rpm)
    }

    public func setAutomatic(index: Int) throws {
        let prefix = "F\(index)"
        try writeUInt8(prefix + "Md", 0)
    }

    /// Diagnostic dump used by `FanDeckCtl diagnose` and installer tests.
    public func diagnosticText() -> String {
        var lines: [String] = []
        for i in 0..<fanCount {
            let p = "F\(i)"
            for suffix in ["Ac", "Tg", "Mn", "Mx", "Md", "St", "Sf"] {
                let key = p + suffix
                do {
                    let raw = try readRaw(key)
                    lines.append("\(key)=\(raw.map { String(format: "%02x", $0) }.joined())")
                } catch {
                    lines.append("\(key)=ERR \(error.localizedDescription)")
                }
            }
        }
        return lines.joined(separator: "\n")
    }
}
