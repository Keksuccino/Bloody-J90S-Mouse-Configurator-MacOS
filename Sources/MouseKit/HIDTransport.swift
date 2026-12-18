import Foundation
import IOKit.hid

/// Errors raised while talking to the mouse.
public enum MouseError: Error, Equatable, Sendable {
    case deviceNotFound
    case openFailed(Int32)
    case transferFailed(Int32)
    case unexpectedReply
    case unsupportedModel(UInt16)
    case addressOutOfRange(UInt16)
    case imageTooLarge(Int)
    case verificationFailed
}

/// Feature-report transport to the vendor collection of the A4Tech J90S (usage page 0xFF32).
///
/// The configuration channel is feature report ID 7, 64 bytes including the report ID. Every packet is
/// `[0x07, command, p2…p7, data…]`; the mouse answers a read with an echo of bytes 0…7 followed by data.
public final class HIDTransport: @unchecked Sendable {
    public static let vendorID = 0x09DA
    public static let productID = 0xFEE7
    public static let reportID: UInt8 = 7
    public static let reportLength = 64

    private let device: IOHIDDevice
    private let lock = NSLock()

    private init(device: IOHIDDevice) {
        self.device = device
    }

    deinit {
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    /// Opens the vendor interface of the first connected J90S. Opening does not seize the device, so the
    /// mouse keeps working normally while it is open.
    public static func open() throws -> HIDTransport {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: vendorID, kIOHIDProductIDKey: productID] as CFDictionary)
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        guard let device = devices.first(where: { (IOHIDDeviceGetProperty($0, kIOHIDMaxFeatureReportSizeKey as CFString) as? Int ?? 0) >= reportLength }) else {
            throw MouseError.deviceNotFound
        }
        let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else { throw MouseError.openFailed(result) }
        return HIDTransport(device: device)
    }

    /// Whether a J90S is plugged in, without opening it.
    public static var isConnected: Bool {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: vendorID, kIOHIDProductIDKey: productID] as CFDictionary)
        return !(IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []).isEmpty
    }

    /// Sends a packet and returns the device's feature report reply.
    public func transact(_ packet: [UInt8]) throws -> [UInt8] {
        lock.lock(); defer { lock.unlock() }
        try setFeature(packet)
        var reply = [UInt8](repeating: 0, count: Self.reportLength)
        var length = CFIndex(reply.count)
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, CFIndex(Self.reportID), &reply, &length)
        guard result == kIOReturnSuccess else { throw MouseError.transferFailed(result) }
        return Array(reply.prefix(length))
    }

    /// Sends a packet without reading a reply (write-type commands).
    public func send(_ packet: [UInt8]) throws {
        lock.lock(); defer { lock.unlock() }
        try setFeature(packet)
    }

    private func setFeature(_ packet: [UInt8]) throws {
        precondition(packet.count == Self.reportLength && packet[0] == Self.reportID)
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(Self.reportID), packet, packet.count)
        guard result == kIOReturnSuccess else { throw MouseError.transferFailed(result) }
    }
}
