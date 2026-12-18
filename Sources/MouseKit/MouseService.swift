import Foundation
import IOKit.hid

/// What the mouse currently holds compared with a configuration.
public enum SyncState: Equatable, Sendable {
    /// Image and sensor block on the mouse match the configuration.
    case inSync
    /// The mouse holds other settings (or none of ours).
    case differs
    /// Neither area holds settings; the firmware runs its built-in behavior.
    case factory
}

/// Snapshot of the connected mouse.
public struct MouseState: Equatable, Sendable {
    public var firmware: FirmwareInfo
    public var status: DeviceStatus
    public var sensorHeader: [UInt16]
    public var imageHeader: [UInt16]
    /// LED brightness 0…3 (command 0x11; kept by the mouse outside the image).
    public var brightness: UInt8

    public init(firmware: FirmwareInfo, status: DeviceStatus, sensorHeader: [UInt16], imageHeader: [UInt16], brightness: UInt8) {
        self.firmware = firmware
        self.status = status
        self.sensorHeader = sensorHeader
        self.imageHeader = imageHeader
        self.brightness = brightness
    }

    public func sync(with configuration: MouseConfiguration) -> SyncState {
        let image = ImageBuilder.build(configuration), sensor = configuration.sensor.block()
        if imageHeader == FlashBlock.expectedHeader(image) && sensorHeader == FlashBlock.expectedHeader(sensor)
            && brightness == configuration.brightness { return .inSync }
        if imageHeader.first != FlashBlock.signature && sensorHeader.first != FlashBlock.signature { return .factory }
        return .differs
    }
}

/// High-level operations on the J90S. Every operation opens the device, verifies the model and retries a
/// few times on transient I/O errors (the vendor interface is briefly unavailable while other software,
/// such as keyboard remappers, re-grabs the device).
public enum MouseService {
    static let attempts = 3

    static func withClient<T>(_ body: (MouseClient, DeviceStatus) throws -> T) throws -> T {
        var lastError: Error = MouseError.deviceNotFound
        for attempt in 0..<attempts {
            do {
                let client = MouseClient(transport: try HIDTransport.open())
                let firmware = try client.firmwareInfo()
                guard firmware.isJ90S else { throw MouseError.unsupportedModel(firmware.modelID) }
                return try body(client, try client.status())
            } catch let error as MouseError {
                switch error {
                case .transferFailed, .openFailed, .unexpectedReply:
                    lastError = error
                    Thread.sleep(forTimeInterval: 0.15 * Double(attempt + 1))
                default:
                    throw error
                }
            }
        }
        throw lastError
    }

    public static func readState() throws -> MouseState {
        try withClient { client, status in
            MouseState(firmware: try client.firmwareInfo(), status: status,
                       sensorHeader: try client.pageHeader(at: status.sensorBlockAddress),
                       imageHeader: try client.pageHeader(at: status.imageStart), brightness: try client.brightness())
        }
    }

    /// Writes whatever differs from `configuration` and applies the sensor settings live.
    /// `progress` receives values from 0 to 1.
    public static func apply(_ configuration: MouseConfiguration, progress: (Double) -> Void = { _ in }) throws {
        let sensor = configuration.sensor.block()
        let image = ImageBuilder.build(configuration)
        try withClient { client, status in
            let writer = FlashWriter(client: client, status: status)
            let imageChanged = try !writer.isCurrent(image, at: status.imageStart)
            let sensorChanged = try !writer.isCurrent(sensor, at: status.sensorBlockAddress)
            progress(0.05)
            if imageChanged {
                try writer.writeImage(image) { progress(0.05 + 0.75 * $0) }
                // The firmware keeps playing the LED program it loaded before; writing the image alone does not
                // change the lights. On the device this sequence made every new program show up: command 0x17,
                // rewriting the sensor block (even unchanged) and a short switch to another DPI level.
                try client.reloadLighting()
                try writer.writeSensorBlock(sensor)
                try nudgeSensor(configuration.sensor, client: client)
            } else if sensorChanged {
                try writer.writeSensorBlock(sensor)
            }
            progress(0.95)
            try client.applyLiveSensor(configuration.sensor.liveBytes())
            try client.setBrightness(configuration.brightness)
            progress(1)
        }
    }

    /// Switches to another DPI level for a moment (with a single level: to a CPI one step away). The caller then
    /// applies the real settings, which ends the switch.
    private static func nudgeSensor(_ settings: SensorSettings, client: MouseClient) throws {
        var other = settings.normalized
        if other.levels.count > 1 {
            other.activeLevel = (other.activeLevel + 1) % other.levels.count
        } else if let level = other.levels.first {
            other.levels[0] = level < SensorSettings.maximumCPI ? level + SensorSettings.cpiStep : level - SensorSettings.cpiStep
        }
        try client.applyLiveSensor(other.liveBytes())
        Thread.sleep(forTimeInterval: 0.3)
    }

    /// Removes the image and the sensor block, so the firmware falls back to its factory behavior.
    public static func restoreFactory() throws {
        try withClient { client, status in
            let writer = FlashWriter(client: client, status: status)
            try writer.clearImage()
            try writer.clearSensorBlock()
            try client.reloadLighting()
        }
    }
}

/// Reports J90S plug and unplug events on the main run loop.
public final class DeviceMonitor {
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let onChange: () -> Void

    public init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: HIDTransport.vendorID, kIOHIDProductIDKey: HIDTransport.productID] as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, _ in
            guard let context else { return }
            Unmanaged<DeviceMonitor>.fromOpaque(context).takeUnretainedValue().onChange()
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, _ in
            guard let context else { return }
            Unmanaged<DeviceMonitor>.fromOpaque(context).takeUnretainedValue().onChange()
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }

    deinit {
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }
}
