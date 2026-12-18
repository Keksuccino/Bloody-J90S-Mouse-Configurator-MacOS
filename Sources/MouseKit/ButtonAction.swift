import Foundation

/// Instruction words of the firmware's macro machine ("Oscar" VM), as encoded by Bloody7's assembler.
enum Op {
    static func keyDown(_ usage: UInt8) -> UInt16 { 0x2100 + UInt16(usage) }
    static func keyUp(_ usage: UInt8) -> UInt16 { 0x2000 + UInt16(usage) }
    static func modifiersDown(_ mask: UInt8) -> UInt16 { 0x2300 + UInt16(mask) }
    static func modifiersUp(_ mask: UInt8) -> UInt16 { 0x2200 + UInt16(mask) }
    static func consumerDown(_ usage: UInt16) -> UInt16 { 0x3400 + (usage & 0x3FF) }
    static func consumerUp(_ usage: UInt16) -> UInt16 { 0x3000 + (usage & 0x3FF) }
    static func buttonsDown(_ mask: UInt8) -> UInt16 { 0x2500 + UInt16(mask) }
    static func buttonsUp(_ mask: UInt8) -> UInt16 { 0x2400 + UInt16(mask) }
    /// Delay in milliseconds, 1…999.
    static func delay(_ milliseconds: Int) -> UInt16 { 0x2800 + UInt16(min(max(milliseconds, 1), 999)) }
    /// Absolute jump to image word `address` (used for table entries that run a program).
    static func goto(_ address: Int) -> UInt16 { 0xC000 | UInt16(address & 0x0FFF) }

    static let wheelUp: UInt16 = 0x262B
    static let wheelDown: UInt16 = 0x262C
    static let dpiCycleUp: UInt16 = 0x2626
    static let dpiCycleDown: UInt16 = 0x2624
    static let dpiIncrease: UInt16 = 0x2627
    static let dpiDecrease: UInt16 = 0x2625
    static let ledNext: UInt16 = 0x2618
    static let ledPrevious: UInt16 = 0x2619
    static let null: UInt16 = 0x262E
    static let macroEnding: UInt16 = 0x262F
}

/// Mouse buttons the firmware can send (HID button bits).
public enum MouseButton: String, Codable, CaseIterable, Sendable {
    case left, right, middle, back, forward

    var mask: UInt8 {
        switch self {
        case .left: 0x01
        case .right: 0x02
        case .middle: 0x04
        case .back: 0x08
        case .forward: 0x10
        }
    }
}

/// Keyboard modifier bits in HID order (left Ctrl … right GUI).
public struct KeyModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let control = KeyModifiers(rawValue: 0x01)
    public static let shift = KeyModifiers(rawValue: 0x02)
    public static let option = KeyModifiers(rawValue: 0x04)
    public static let command = KeyModifiers(rawValue: 0x08)
}

/// What a button or wheel direction does. The programs mirror Bloody7's templates so the firmware sees
/// exactly the instruction sequences it was built for.
public enum ButtonAction: Codable, Hashable, Sendable {
    case disabled
    case mouse(MouseButton)
    case doubleClick
    case wheelUp
    case wheelDown
    /// A keyboard key (HID usage page 0x07) with optional modifiers. Usages 0xE0…0xE7 are modifier keys.
    case key(usage: UInt8, modifiers: KeyModifiers)
    /// A media/consumer key (HID usage page 0x0C, usage ≤ 0x3FF).
    case media(usage: UInt16)
    case dpiCycle
    case dpiUp
    case dpiDown
    case lightingNext

    /// Press and release programs. In `combined` mode (wheel directions) everything runs on the single
    /// event the firmware raises, so the release part is folded into the press program.
    func programs(combined: Bool) -> (press: [UInt16], release: [UInt16]) {
        switch self {
        case .disabled:
            return ([], [])
        case .mouse(let button):
            return fold(press: [Op.buttonsDown(button.mask)], release: [Op.buttonsUp(button.mask)], combined: combined, separator: nil)
        case .doubleClick:
            let delay = Op.delay(64)
            let left = MouseButton.left.mask
            return ([Op.buttonsDown(left), delay, Op.buttonsUp(left), delay, Op.buttonsDown(left), delay, Op.buttonsUp(left), Op.macroEnding], [])
        case .wheelUp:
            return ([Op.wheelUp], [])
        case .wheelDown:
            return ([Op.wheelDown], [])
        case .key(let usage, let modifiers):
            return keyPrograms(usage: usage, modifiers: modifiers, combined: combined)
        case .media(let usage):
            return fold(press: [Op.consumerDown(usage)], release: [Op.consumerUp(usage)], combined: combined, separator: nil)
        case .dpiCycle:
            return ([Op.dpiCycleUp], [])
        case .dpiUp:
            return ([Op.dpiIncrease], [])
        case .dpiDown:
            return ([Op.dpiDecrease], [])
        case .lightingNext:
            return ([Op.ledNext], [])
        }
    }

    /// Bloody7 type 6: modifier downs in bit order, then the key; release in reverse. Multi-word programs
    /// end with MacroEnding. Combined mode appends a 16 ms delay and the whole release program (including
    /// its own MacroEnding) to the press program, then one more MacroEnding, exactly like Bloody7.
    private func keyPrograms(usage: UInt8, modifiers: KeyModifiers, combined: Bool) -> (press: [UInt16], release: [UInt16]) {
        var mask = modifiers.rawValue
        let isModifierKey = (0xE0...0xE7).contains(usage)
        if isModifierKey { mask |= 1 << (usage - 0xE0) }
        let bits = (0..<8).map { UInt8(1) << $0 }.filter { mask & $0 != 0 }
        var press = bits.map(Op.modifiersDown)
        var release: [UInt16] = []
        if usage > 0, !isModifierKey {
            press.append(Op.keyDown(usage))
            release.append(Op.keyUp(usage))
        }
        release += bits.reversed().map(Op.modifiersUp)
        if press.count > 1, !combined { press.append(Op.macroEnding) }
        if release.count > 1 { release.append(Op.macroEnding) }
        guard combined else { return (press, release) }
        return (press + (release.isEmpty ? [] : [Op.delay(16)]) + release + [Op.macroEnding], [])
    }

    private func fold(press: [UInt16], release: [UInt16], combined: Bool, separator: UInt16?) -> (press: [UInt16], release: [UInt16]) {
        guard combined else { return (press, release) }
        return (press + (separator.map { [$0] } ?? []) + release + [Op.macroEnding], [])
    }
}
