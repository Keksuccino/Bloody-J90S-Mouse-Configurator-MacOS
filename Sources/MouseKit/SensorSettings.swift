import Foundation

/// Sensitivity settings stored in the 128-word sensor block ("SenseFlash"), built like Bloody7's
/// message 0x420 handler (0x42bfc4) for the J90S sensor type 3326.
public struct SensorSettings: Codable, Hashable, Sendable {
    public static let minimumCPI = 100
    public static let maximumCPI = 8000
    public static let cpiStep = 100
    public static let maximumLevels = 5
    public static let reportRates = [125, 250, 500, 1000, 2000]

    /// CPI per level (1…5 levels, same value for X and Y).
    public var levels: [Int]
    /// Index of the level that is active after writing.
    public var activeLevel: Int
    public var reportRate: Int

    public init(levels: [Int] = [800, 1000, 1600, 2000, 3200], activeLevel: Int = 0, reportRate: Int = 1000) {
        self.levels = levels
        self.activeLevel = activeLevel
        self.reportRate = reportRate
    }

    /// Settings clamped to what the firmware and the J90S accept.
    public var normalized: SensorSettings {
        var copy = self
        copy.levels = Array(levels.prefix(Self.maximumLevels)).map { min(max($0, Self.minimumCPI), Self.maximumCPI) }
        if copy.levels.isEmpty { copy.levels = [800] }
        copy.activeLevel = min(max(activeLevel, 0), copy.levels.count - 1)
        if !Self.reportRates.contains(copy.reportRate) { copy.reportRate = 1000 }
        return copy
    }

    /// Sensor register words for one CPI value: X scale, Y scale (0x40 = 1.0) and resolution
    /// (Bloody7 converter 0x439c84 for sensor 3326, equal X and Y).
    static func registers(cpi: Int) -> (UInt16, UInt16, UInt16) {
        let value = min(max(cpi, 1), maximumCPI)
        if value <= 5000 {
            return (0x40, 0x40, UInt16(max((value + 22) / 43 - 1, 0)))
        }
        // Above 5000 the resolution register saturates (115) and the firmware scales by value / 5000.
        let scale = UInt16((Double(value) / (5000.0 / 64.0) + 0.5).rounded(.down))
        return (scale, scale, 115)
    }

    static func reportRateCode(_ rate: Int) -> UInt16 {
        rate == 2000 ? 0x11 : UInt16(1000 / max(rate, 1))
    }

    /// The sealed 128-word sensor block.
    public func block() -> [UInt16] {
        let settings = normalized
        var words = [UInt16](repeating: 0, count: FlashWriter.sensorBlockLength)
        words[4] = UInt16(settings.levels.count - 1)
        words[5] = UInt16(settings.activeLevel)
        for index in 0..<Self.maximumLevels {
            // Unused levels repeat the last configured value, which keeps every slot a valid CPI.
            let cpi = settings.levels[min(index, settings.levels.count - 1)]
            let registers = Self.registers(cpi: cpi)
            words[6 + index * 3] = registers.0
            words[7 + index * 3] = registers.1
            words[8 + index * 3] = registers.2
        }
        words[0x1E] = Self.reportRateCode(settings.reportRate)
        // Option word: no custom lift-off distance (flag 0x40 clear); lift bits as Bloody7 computes them for
        // the default lift level (sensor 3326: 15 - index).
        words[0x1F] = 0x0F
        // Sniper CPI word: Bloody7 stores sniperCPI / 50 - 1; 400 CPI is its default.
        words[0x24] = 400 / 50 - 1
        // Fine-CPI table for "accurate" steps 50…800 CPI: (resolution << 8) | xScale.
        for index in 0..<16 {
            let registers = Self.registers(cpi: 50 + index * 50)
            words[0x25 + index] = registers.2 << 8 | (registers.0 & 0xFF)
        }
        FlashBlock.seal(&words)
        return words
    }

    /// Command 0x0D payload that applies the active level immediately.
    public func liveBytes() -> [UInt8] {
        let settings = normalized
        let registers = Self.registers(cpi: settings.levels[settings.activeLevel])
        return [
            UInt8(settings.levels.count - 1), UInt8(settings.activeLevel),
            UInt8(registers.0 & 0xFF), UInt8(registers.1 & 0xFF), UInt8(registers.2 & 0xFF),
            UInt8(Self.reportRateCode(settings.reportRate)), UInt8(registers.0 >> 8), UInt8(registers.1 >> 8),
        ]
    }
}
