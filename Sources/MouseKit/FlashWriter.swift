import Foundation

/// Header shared by the main image and the sensor block, as written by Bloody7:
/// word 0 = 0xA4A4 signature (written last), word 1 = 0xFFFF, word 2 = CheckSum1, word 3 = CheckSum2.
/// CheckSum1 is the 16-bit sum of all words from index 4 on, CheckSum2 the 16-bit sum of `word * index`.
public enum FlashBlock {
    public static let signature: UInt16 = 0xA4A4
    static let placeholder: UInt16 = 0xFFFF

    /// Fills words 0…3 of `words`. Word 0 stays a placeholder until the writer stamps the signature.
    public static func seal(_ words: inout [UInt16]) {
        precondition(words.count >= 4)
        let sums = checksums(words)
        words[0] = placeholder
        words[1] = placeholder
        words[2] = sums.0
        words[3] = sums.1
    }

    public static func checksums(_ words: [UInt16]) -> (UInt16, UInt16) {
        var sum: UInt16 = 0, weighted: UInt16 = 0
        for index in 4..<words.count {
            sum &+= words[index]
            weighted &+= words[index] &* UInt16(truncatingIfNeeded: index)
        }
        return (sum, weighted)
    }

    /// The four header words a sealed block shows on the device after it was written.
    public static func expectedHeader(_ words: [UInt16]) -> [UInt16] {
        [signature, placeholder, words[2], words[3]]
    }
}

/// Writes sealed blocks into the two flash areas the firmware reserves for user data, using the same
/// sequence as Bloody7: write mode on, 16-word blocks, signature last, write mode off, then a read-back of
/// the header. Any address outside the sensor block or the user image area is refused.
public struct FlashWriter: Sendable {
    let client: MouseClient
    let status: DeviceStatus

    public init(client: MouseClient, status: DeviceStatus) {
        self.client = client
        self.status = status
    }

    public static let sensorBlockLength = 128

    /// Whether the area already holds exactly this sealed block (Bloody7 skips rewriting in that case).
    public func isCurrent(_ words: [UInt16], at address: UInt16) throws -> Bool {
        try client.pageHeader(at: address) == FlashBlock.expectedHeader(words)
    }

    public func writeSensorBlock(_ words: [UInt16]) throws {
        precondition(words.count == Self.sensorBlockLength)
        try write(words, at: status.sensorBlockAddress)
    }

    /// `progress` receives values from 0 to 1 while the blocks are written.
    public func writeImage(_ words: [UInt16], progress: (Double) -> Void = { _ in }) throws {
        guard words.count <= status.imageCapacity else { throw MouseError.imageTooLarge(words.count) }
        try write(words, at: status.imageStart, progress: progress)
    }

    /// Makes the firmware ignore the area again by overwriting its first block (no 0xA4A4 signature).
    public func clear(at address: UInt16) throws {
        try checkRange(address, count: 16)
        try client.setWriteMode(true)
        defer { try? client.setWriteMode(false) }
        try client.writeWords([UInt16](repeating: 0, count: 16), at: address, erase: true)
    }

    public func clearImage() throws { try clear(at: status.imageStart) }
    public func clearSensorBlock() throws { try clear(at: status.sensorBlockAddress) }

    private func write(_ words: [UInt16], at address: UInt16, progress: (Double) -> Void = { _ in }) throws {
        try checkRange(address, count: words.count)
        try client.setWriteMode(true)
        do {
            // Bloody7 waits 3 ms after entering write mode.
            Thread.sleep(forTimeInterval: 0.003)
            var offset = 0
            while offset < words.count {
                let block = Array(words[offset..<min(offset + 16, words.count)])
                try client.writeWords(block, at: address + UInt16(offset), erase: true)
                offset += 16
                progress(Double(min(offset, words.count)) / Double(words.count))
            }
            try client.writeWords([FlashBlock.signature], at: address, erase: false)
        } catch {
            try? client.setWriteMode(false)
            throw error
        }
        try client.setWriteMode(false)
        guard try isCurrent(words, at: address) else { throw MouseError.verificationFailed }
    }

    private func checkRange(_ address: UInt16, count: Int) throws {
        let start = Int(address), end = start + count
        let sensor = Int(status.sensorBlockAddress)..<(Int(status.sensorBlockAddress) + Self.sensorBlockLength)
        let image = Int(status.imageStart)..<(Int(status.imageStart) + status.imageCapacity)
        let inSensor = sensor.contains(start) && end <= sensor.upperBound
        let inImage = image.contains(start) && end <= image.upperBound
        // Sanity limits for the J90S layout (0x2400 sensor block, 0x2600…0x3E00 image area).
        let plausible = status.sensorBlockAddress >= 0x2000 && status.imageStart >= 0x2000 && status.imageEnd <= 0x4000
        guard plausible, inSensor || inImage else { throw MouseError.addressOutOfRange(address) }
    }
}
