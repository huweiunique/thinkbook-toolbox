import Foundation

/// 21D1's stock thermal zone reports decikelvin. No fan/GPU values are inferred.
public struct Sensors: Equatable, Sendable {
    public var cpuTempC: Int?
    public var gpuTempC: Int?
    public var fan1RPM: Int?
    public var fan2RPM: Int?

    init(cpuRawDecikelvin raw: UInt32) {
        // TZ01 returns 0x0B74 when the EC path is unavailable; the same value can
        // represent a real 20 C, so treating it as unknown is deliberately conservative.
        if raw != 0x0B74, (2732...3982).contains(raw) {
            cpuTempC = Int((Double(raw) / 10.0 - 273.15).rounded())
        }
    }
}

extension ThinkBook {
    public func readSensors() -> Sensors? {
        guard let raw = try? vpc.call(.CPU_TEMP) else { return nil }
        return Sensors(cpuRawDecikelvin: raw)
    }
}
