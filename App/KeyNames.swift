import AppKit
import Carbon.HIToolbox
import MouseKit

/// Converts between macOS virtual key codes, HID keyboard usages (what the mouse sends) and display names.
enum KeyNames {
    /// macOS virtual key code → HID usage (page 0x07).
    static let usageForKeyCode: [UInt16: UInt8] = [
        0x00: 0x04, 0x0B: 0x05, 0x08: 0x06, 0x02: 0x07, 0x0E: 0x08, 0x03: 0x09, 0x05: 0x0A, 0x04: 0x0B, 0x22: 0x0C,
        0x26: 0x0D, 0x28: 0x0E, 0x25: 0x0F, 0x2E: 0x10, 0x2D: 0x11, 0x1F: 0x12, 0x23: 0x13, 0x0C: 0x14, 0x0F: 0x15,
        0x01: 0x16, 0x11: 0x17, 0x20: 0x18, 0x09: 0x19, 0x0D: 0x1A, 0x07: 0x1B, 0x10: 0x1C, 0x06: 0x1D,
        0x12: 0x1E, 0x13: 0x1F, 0x14: 0x20, 0x15: 0x21, 0x17: 0x22, 0x16: 0x23, 0x1A: 0x24, 0x1C: 0x25, 0x19: 0x26, 0x1D: 0x27,
        0x24: 0x28, 0x35: 0x29, 0x33: 0x2A, 0x30: 0x2B, 0x31: 0x2C, 0x1B: 0x2D, 0x18: 0x2E, 0x21: 0x2F, 0x1E: 0x30,
        0x2A: 0x31, 0x29: 0x33, 0x27: 0x34, 0x32: 0x35, 0x2B: 0x36, 0x2F: 0x37, 0x2C: 0x38, 0x0A: 0x64,
        0x7A: 0x3A, 0x78: 0x3B, 0x63: 0x3C, 0x76: 0x3D, 0x60: 0x3E, 0x61: 0x3F, 0x62: 0x40, 0x64: 0x41, 0x65: 0x42,
        0x6D: 0x43, 0x67: 0x44, 0x6F: 0x45, 0x69: 0x68, 0x6B: 0x69, 0x71: 0x6A, 0x6A: 0x6B, 0x40: 0x6C, 0x4F: 0x6D,
        0x50: 0x6E, 0x5A: 0x6F,
        0x73: 0x4A, 0x74: 0x4B, 0x75: 0x4C, 0x77: 0x4D, 0x79: 0x4E, 0x7C: 0x4F, 0x7B: 0x50, 0x7D: 0x51, 0x7E: 0x52,
        0x47: 0x53, 0x4B: 0x54, 0x43: 0x55, 0x4E: 0x56, 0x45: 0x57, 0x4C: 0x58, 0x53: 0x59, 0x54: 0x5A, 0x55: 0x5B,
        0x56: 0x5C, 0x57: 0x5D, 0x58: 0x5E, 0x59: 0x5F, 0x5B: 0x60, 0x5C: 0x61, 0x52: 0x62, 0x41: 0x63, 0x51: 0x67,
    ]

    /// Modifier keys (virtual key code → HID usage 0xE0…0xE7, left then right).
    static let modifierUsageForKeyCode: [UInt16: UInt8] = [
        0x3B: 0xE0, 0x38: 0xE1, 0x3A: 0xE2, 0x37: 0xE3, 0x3E: 0xE4, 0x3C: 0xE5, 0x3D: 0xE6, 0x36: 0xE7,
    ]

    /// The generic modifier flag of a modifier key usage (left and right share one).
    static func modifier(forUsage usage: UInt8) -> KeyModifiers {
        KeyModifiers(rawValue: 1 << ((usage - 0xE0) % 4))
    }

    static let keyCodeForUsage: [UInt8: UInt16] = Dictionary(uniqueKeysWithValues: usageForKeyCode.map { ($1, $0) })

    /// Keys whose label is not a printed character.
    static let symbolNames: [UInt8: String] = [
        0x28: "↩", 0x29: "⎋", 0x2A: "⌫", 0x2B: "⇥", 0x2C: "␣", 0x4C: "⌦", 0x4A: "↖", 0x4D: "↘",
        0x4B: "⇞", 0x4E: "⇟", 0x4F: "→", 0x50: "←", 0x51: "↓", 0x52: "↑", 0x53: "⌧", 0x58: "⌤",
        0xE0: "⌃", 0xE1: "⇧", 0xE2: "⌥", 0xE3: "⌘", 0xE4: "⌃", 0xE5: "⇧", 0xE6: "⌥", 0xE7: "⌘",
    ]

    static func modifiers(from flags: NSEvent.ModifierFlags) -> KeyModifiers {
        var modifiers: KeyModifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.command) { modifiers.insert(.command) }
        return modifiers
    }

    /// "⌃⌥⇧⌘K" style label, using the character the current keyboard layout prints for the key.
    static func shortcutLabel(usage: UInt8, modifiers: KeyModifiers) -> String {
        modifierSymbols(modifiers) + keyLabel(usage: usage)
    }

    static func modifierSymbols(_ modifiers: KeyModifiers) -> String {
        var label = ""
        if modifiers.contains(.control) { label += "⌃" }
        if modifiers.contains(.option) { label += "⌥" }
        if modifiers.contains(.shift) { label += "⇧" }
        if modifiers.contains(.command) { label += "⌘" }
        return label
    }

    static func keyLabel(usage: UInt8) -> String {
        if let symbol = symbolNames[usage] { return symbol }
        if (0x3A...0x45).contains(usage) { return "F\(Int(usage) - 0x39)" }
        if (0x68...0x6F).contains(usage) { return "F\(Int(usage) - 0x68 + 13)" }
        if let keyCode = keyCodeForUsage[usage], let character = character(forKeyCode: keyCode) { return character }
        return String(format: "0x%02X", usage)
    }

    /// The character the key produces in the current keyboard layout, without modifiers.
    private static func character(forKeyCode keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { buffer -> OSStatus in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text.uppercased()
    }
}

/// Media keys offered in the action menu (HID consumer usages).
enum MediaKey: UInt16, CaseIterable, Identifiable {
    case playPause = 0xCD, nextTrack = 0xB5, previousTrack = 0xB6, volumeUp = 0xE9, volumeDown = 0xEA, mute = 0xE2

    var id: UInt16 { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .playPause: "Play/Pause"
        case .nextTrack: "Next Track"
        case .previousTrack: "Previous Track"
        case .volumeUp: "Volume Up"
        case .volumeDown: "Volume Down"
        case .mute: "Mute"
        }
    }

    var symbol: String {
        switch self {
        case .playPause: "playpause.fill"
        case .nextTrack: "forward.end.fill"
        case .previousTrack: "backward.end.fill"
        case .volumeUp: "speaker.wave.3.fill"
        case .volumeDown: "speaker.wave.1.fill"
        case .mute: "speaker.slash.fill"
        }
    }
}
