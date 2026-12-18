import Foundation

/// Flash layout reported by the firmware (command 0x05).
public struct DeviceStatus: Equatable, Sendable {
    /// Word address of the 128-word sensor ("SenseFlash") block.
    public var sensorBlockAddress: UInt16
    /// First word address of the user image area.
    public var imageStart: UInt16
    /// End (exclusive) of the user image area.
    public var imageEnd: UInt16

    public init(sensorBlockAddress: UInt16, imageStart: UInt16, imageEnd: UInt16) {
        self.sensorBlockAddress = sensorBlockAddress
        self.imageStart = imageStart
        self.imageEnd = imageEnd
    }

    /// Words Bloody7 allows an image to use: the area minus a 0x200-word reserve.
    public var imageCapacity: Int { max(0, Int(imageEnd) - Int(imageStart) - 0x200) }
}

/// Firmware identity (command 0x1F).
public struct FirmwareInfo: Equatable, Sendable {
    /// Model ID including the core index in the low two bits (J90S: 0x04E4…0x04E7).
    public var modelID: UInt16
    public var version: UInt16

    public init(modelID: UInt16, version: UInt16) {
        self.modelID = modelID
        self.version = version
    }

    /// The J90S model family (firmware files `J90S_P3332S_4E4_*`).
    public var isJ90S: Bool { modelID & 0xFFFC == 0x04E4 }
}

/// Builds and sends the J90S configuration commands. Only commands recovered from Bloody7 and known to be
/// harmless are implemented; firmware programming (0x01), raw SPI (0x21) and boot-mode commands are
/// deliberately absent.
public struct MouseClient: Sendable {
    let transport: HIDTransport

    public init(transport: HIDTransport) {
        self.transport = transport
    }

    /// 64-byte packet `[0x07, command, params…]` with optional data starting at byte 8.
    static func packet(_ command: UInt8, _ params: [UInt8] = [], data: [UInt8] = []) -> [UInt8] {
        precondition(params.count <= 6 && data.count <= HIDTransport.reportLength - 8)
        var packet = [UInt8](repeating: 0, count: HIDTransport.reportLength)
        packet[0] = HIDTransport.reportID
        packet[1] = command
        packet.replaceSubrange(2..<(2 + params.count), with: params)
        packet.replaceSubrange(8..<(8 + data.count), with: data)
        return packet
    }

    /// Sends a read command and returns `count` data bytes. Like Bloody7, the 8-byte header echo is checked.
    func read(_ command: UInt8, _ params: [UInt8] = [], count: Int, checkFullEcho: Bool = true) throws -> [UInt8] {
        let request = Self.packet(command, params)
        let reply = try transport.transact(request)
        guard reply.count >= 8 + count else { throw MouseError.unexpectedReply }
        let echoLength = checkFullEcho ? 8 : 2
        guard Array(reply[0..<echoLength]) == Array(request[0..<echoLength]) else { throw MouseError.unexpectedReply }
        return Array(reply[8..<(8 + count)])
    }

    public func status() throws -> DeviceStatus {
        let data = try read(0x05, count: 0x28)
        return DeviceStatus(sensorBlockAddress: data.word(at: 4), imageStart: data.word(at: 6), imageEnd: data.word(at: 8))
    }

    public func firmwareInfo() throws -> FirmwareInfo {
        let data = try read(0x1F, count: 10)
        return FirmwareInfo(modelID: data.word(at: 2), version: data.word(at: 4))
    }

    /// First four words of the flash page starting at `address`. The firmware only answers page starts.
    public func pageHeader(at address: UInt16) throws -> [UInt16] {
        let data = try read(0x2F, [0x00, UInt8(address >> 8), UInt8(address & 0xFF), 0, 0, 0], count: 8, checkFullEcho: false)
        return (0..<4).map { data.word(at: 2 * $0) }
    }

    /// Enters (`true`) or leaves flash write mode (command 0x20).
    func setWriteMode(_ enabled: Bool) throws {
        _ = try read(0x20, [0, 0, 0, 0, 0, enabled ? 1 : 0], count: 1)
    }

    /// Writes up to 16 words (command 0x2F). Image blocks use `erase: true`; Bloody7 writes the final
    /// signature word with `erase: false`.
    func writeWords(_ words: [UInt16], at address: UInt16, erase: Bool) throws {
        precondition((1...16).contains(words.count))
        let lengthCode = UInt8((words.count - 1) * 8 + 1)
        let data = words.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }
        try transport.send(Self.packet(0x2F, [lengthCode, UInt8(address >> 8), UInt8(address & 0xFF), erase ? 0x80 : 0x00, 0, 0], data: data))
    }

    /// Applies sensor settings immediately (command 0x0D, 8 bytes; see `SensorSettings.liveBytes`).
    public func applyLiveSensor(_ bytes: [UInt8]) throws {
        precondition(bytes.count == 8)
        try transport.send(Self.packet(0x0D, data: bytes))
    }

    /// LED brightness level 0…3 (command 0x11).
    public func brightness() throws -> UInt8 {
        try read(0x11, count: 1)[0]
    }

    /// Command 0x17 (Bloody7 `Hid_oscarled`, no data), one of the steps that make the firmware pick up a newly
    /// written LED program (see `MouseService.apply`).
    public func reloadLighting() throws {
        try transport.send(Self.packet(0x17))
    }

    public func setBrightness(_ level: UInt8) throws {
        try transport.send(Self.packet(0x11, [0, 0, 0x80], data: [min(level, 3)]))
    }
}

extension Array where Element == UInt8 {
    /// Little-endian 16-bit word at byte offset `offset`.
    func word(at offset: Int) -> UInt16 {
        UInt16(self[offset]) | UInt16(self[offset + 1]) << 8
    }
}
