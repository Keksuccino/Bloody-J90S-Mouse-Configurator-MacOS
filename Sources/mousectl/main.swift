// mousectl: command-line access to the J90S configuration protocol, used for testing MouseKit on the
// real mouse. Usage:
//   mousectl info
//   mousectl state                            what the app sees: MouseService.readState and the sync state of the default configuration
//   mousectl image [--write] [--discover]     build (and optionally write) the default or discovery image
//   mousectl sensor [--write] [--levels 800,1600] [--active 0] [--rate 1000]
//   mousectl clear-image | clear-sensor       make the firmware fall back to its built-in settings
//   mousectl monitor <seconds>                print input reports of all mouse interfaces
import Foundation
import IOKit.hid
import CoreGraphics
import MouseKit

func hex(_ words: [UInt16]) -> String { words.map { String(format: "%04x", $0) }.joined(separator: " ") }

func value(_ name: String, in args: [String]) -> String? {
    guard let index = args.firstIndex(of: name), index + 1 < args.count else { return nil }
    return args[index + 1]
}

func connect() throws -> (MouseClient, DeviceStatus) {
    let client = MouseClient(transport: try HIDTransport.open())
    let info = try client.firmwareInfo()
    guard info.isJ90S else { throw MouseError.unsupportedModel(info.modelID) }
    return (client, try client.status())
}

func info() throws {
    let (client, status) = try connect()
    let firmware = try client.firmwareInfo()
    print(String(format: "model %04x version %04x", firmware.modelID, firmware.version))
    print(String(format: "sensor block %04x, image %04x..%04x (capacity %d words)", status.sensorBlockAddress, status.imageStart, status.imageEnd, status.imageCapacity))
    print("sensor header:", hex(try client.pageHeader(at: status.sensorBlockAddress)))
    print("image header: ", hex(try client.pageHeader(at: status.imageStart)))
    print("brightness:", try client.brightness())
}

/// Discovery image: slot 0 stays left click, every other slot types its own letter (slot k -> usage 4 + k).
func discoverySlots() -> [ButtonAction] {
    (0..<24).map { $0 == 0 ? .mouse(.left) : .key(usage: UInt8(4 + $0), modifiers: []) }
}

func image(_ args: [String]) throws {
    let words = args.contains("--discover")
        ? ImageBuilder.build(slots: discoverySlots(), wheelUp: .wheelUp, wheelDown: .wheelDown, lighting: .rainbow, debounce: 1)
        : ImageBuilder.build(MouseConfiguration())
    print("image: \(words.count) words")
    for offset in stride(from: 0, to: words.count, by: 16) {
        print(String(format: "%04x:", offset), hex(Array(words[offset..<min(offset + 16, words.count)])))
    }
    guard args.contains("--write") else { return }
    let (client, status) = try connect()
    try FlashWriter(client: client, status: status).writeImage(words)
    print("written and verified:", hex(try client.pageHeader(at: status.imageStart)))
}

func sensor(_ args: [String]) throws {
    var settings = SensorSettings()
    if let levels = value("--levels", in: args) { settings.levels = levels.split(separator: ",").compactMap { Int($0) } }
    if let active = value("--active", in: args).flatMap(Int.init) { settings.activeLevel = active }
    if let rate = value("--rate", in: args).flatMap(Int.init) { settings.reportRate = rate }
    let block = settings.block()
    print("levels \(settings.normalized.levels) active \(settings.normalized.activeLevel) rate \(settings.normalized.reportRate)")
    for offset in stride(from: 0, to: block.count, by: 16) {
        print(String(format: "%04x:", offset), hex(Array(block[offset..<offset + 16])))
    }
    print("live:", settings.liveBytes().map { String(format: "%02x", $0) }.joined(separator: " "))
    guard args.contains("--write") else { return }
    let (client, status) = try connect()
    try FlashWriter(client: client, status: status).writeSensorBlock(block)
    try client.applyLiveSensor(settings.liveBytes())
    print("written and verified:", hex(try client.pageHeader(at: status.sensorBlockAddress)))
}

/// Prints raw input reports from every interface of the mouse and decodes keyboard usages.
func monitor(seconds: Double) {
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: HIDTransport.vendorID, kIOHIDProductIDKey: HIDTransport.productID] as CFDictionary)
    let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
    var buffers: [UnsafeMutablePointer<UInt8>] = []
    for device in devices {
        let open = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        let usage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? Int ?? 0
        print("interface usage \(usage) open 0x\(String(UInt32(bitPattern: open), radix: 16))")
        let size = 64
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        buffers.append(buffer)
        IOHIDDeviceRegisterInputReportCallback(device, buffer, size, { context, _, _, _, reportID, report, length in
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            var line = "usage \(Int(bitPattern: context)) report \(reportID): " + bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
            // NKRO keyboard report 1 (interface 2): modifier byte then a usage bitmap.
            if reportID == 1, length > 2 {
                let base = bytes.first == 1 ? 1 : 0
                var keys: [Int] = []
                for (index, byte) in bytes.dropFirst(base + 1).enumerated() where byte != 0 {
                    for bit in 0..<8 where byte & (1 << bit) != 0 { keys.append(index * 8 + bit) }
                }
                if !keys.isEmpty { line += "  keys " + keys.map { String(format: "0x%02x", $0) }.joined(separator: ",") }
            }
            print(line)
            fflush(stdout)
        }, UnsafeMutableRawPointer(bitPattern: usage))
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
    }
    // System-level key events too, because another app may hold the mouse's boot keyboard interface.
    let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
    let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask, callback: { _, _, event, _ in
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
        print("key event: keycode \(event.getIntegerValueField(.keyboardEventKeycode)) '\(String(utf16CodeUnits: chars, count: length))'")
        fflush(stdout)
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
    if let tap {
        CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0), .defaultMode)
        CGEvent.tapEnable(tap: tap, enable: true)
    } else {
        print("key event tap unavailable (no Input Monitoring permission)")
    }
    print("monitoring for \(seconds) s"); fflush(stdout)
    CFRunLoopRunInMode(.defaultMode, seconds, false)
    buffers.forEach { $0.deallocate() }
}

let args = Array(CommandLine.arguments.dropFirst())
do {
    switch args.first {
    case "info": try info()
    case "state":
        let state = try MouseService.readState()
        print("sensor header:", hex(state.sensorHeader))
        print("image header: ", hex(state.imageHeader))
        print("default configuration:", state.sync(with: MouseConfiguration()))
    case "image": try image(args)
    case "sensor": try sensor(args)
    case "clear-image":
        let (client, status) = try connect()
        try FlashWriter(client: client, status: status).clearImage()
        print("image header:", hex(try client.pageHeader(at: status.imageStart)))
    case "clear-sensor":
        let (client, status) = try connect()
        try FlashWriter(client: client, status: status).clearSensorBlock()
        print("sensor header:", hex(try client.pageHeader(at: status.sensorBlockAddress)))
    case "monitor": monitor(seconds: Double(args.dropFirst().first ?? "10") ?? 10)
    default: print("usage: mousectl info | state | image [--write] [--discover] | sensor [--write] [--levels a,b] [--active n] [--rate hz] | clear-image | clear-sensor | monitor <s>")
    }
} catch {
    print("error: \(error)")
    exit(1)
}
