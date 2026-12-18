import Foundation

extension MouseControl: CodingKeyRepresentable {}

/// Builds the user image the firmware loads from flash, in the layout Bloody7's compiler (Oc_major,
/// MCU-only path) produces for one profile:
///
/// ```
/// [0…15]   header: sig, 0xFFFF, CheckSum1, CheckSum2, profile, option, debounce,
///          root mouse, root wheel, root keyboard, root backlight, root shoot, 0xFFFF, LED list, 0, 0
/// [16…]    code area: multi-word key programs (table entries jump here with 0xC000 | address)
///          shoot table (22 words, unused here)
///          backlight (effect << 8 | R, G << 8 | B)
///          mouse key table (24 slots × press, release) + root list
///          wheel table (down, up) + root list
///          keyboard table (162 slots × press, release; all null on a mouse) + root list
///          5 LED animation programs + LED list (5 × start, 0)
/// ```
public enum ImageBuilder {
    static let headerWords = 16
    static let mouseSlots = 24
    static let keyboardSlots = 162
    static let lightingSlots = 5

    enum Header {
        static let profile = 4, option = 5, debounce = 6, rootMouse = 7, rootWheel = 8, rootKeyboard = 9
        static let rootBacklight = 10, rootShoot = 11, reserved = 12, lightingList = 13, mcuIndex = 14
    }

    public static func build(_ configuration: MouseConfiguration) -> [UInt16] {
        var slots = [ButtonAction](repeating: .disabled, count: mouseSlots)
        for control in MouseControl.allCases { slots[control.slot] = configuration.action(for: control) }
        return build(slots: slots, wheelUp: configuration.wheelUp, wheelDown: configuration.wheelDown,
                     lighting: configuration.lighting, debounce: configuration.debounce)
    }

    /// Builds an image from raw slot assignments (`slots[k]` = key slot k of the 24-slot mouse table).
    public static func build(slots: [ButtonAction], wheelUp wheelUpAction: ButtonAction, wheelDown wheelDownAction: ButtonAction,
                             lighting: LightingEffect, debounce: UInt16) -> [UInt16] {
        precondition(slots.count == mouseSlots)
        var image = [UInt16](repeating: 0, count: headerWords)
        var programs: [[UInt16]: UInt16] = [:]

        /// Table entry for a program: inline for one word, a jump into the code area for longer ones
        /// (identical programs share one copy, as in Bloody7), null for nothing.
        func entry(_ program: [UInt16]) -> UInt16 {
            switch program.count {
            case 0: return Op.null
            case 1: return program[0]
            default:
                if let existing = programs[program] { return existing }
                let jump = Op.goto(image.count)
                image += program
                programs[program] = jump
                return jump
            }
        }

        // Code area and slot entries.
        var mouseEntries = [UInt16](repeating: Op.null, count: mouseSlots * 2)
        for (slot, action) in slots.enumerated() {
            let programs = action.programs(combined: false)
            mouseEntries[slot * 2] = entry(programs.press)
            mouseEntries[slot * 2 + 1] = entry(programs.release)
        }
        let wheelUp = entry(wheelUpAction.programs(combined: true).press)
        let wheelDown = entry(wheelDownAction.programs(combined: true).press)

        // Shoot table: press entries, release entries, adjust parameters, spare word, key-9 flags.
        image[Header.rootShoot] = UInt16(image.count)
        image += [UInt16](repeating: Op.null, count: 16) + [UInt16](repeating: 0, count: 6)

        // Backlight words for the single profile (effect 0).
        let color = lighting.representativeColor
        image[Header.rootBacklight] = UInt16(image.count)
        image += [UInt16(color.red), UInt16(color.green) << 8 | UInt16(color.blue)]

        let mouseTable = UInt16(image.count)
        image += mouseEntries
        image[Header.rootMouse] = UInt16(image.count)
        image.append(mouseTable)

        let wheelTable = UInt16(image.count)
        image += [wheelDown, wheelUp]
        image[Header.rootWheel] = UInt16(image.count)
        image.append(wheelTable)

        let keyboardTable = UInt16(image.count)
        image += [UInt16](repeating: Op.null, count: keyboardSlots * 2)
        image[Header.rootKeyboard] = UInt16(image.count)
        image.append(keyboardTable)

        // LED animation programs: every slot shows the chosen effect, so cycling modes keeps it. Short programs get
        // one copy per slot like Bloody7 writes them; long ones (breathing animations) would not fit five times, so
        // they are stored once and every slot points at that copy.
        let program = lighting.words()
        let isShared = program.count > LightingEffect.sharedProgramThreshold
        var lightingStarts: [UInt16] = []
        for slot in 0..<lightingSlots {
            if isShared, slot > 0 {
                lightingStarts.append(lightingStarts[0])
            } else {
                lightingStarts.append(UInt16(image.count))
                image += program
            }
        }
        image[Header.lightingList] = UInt16(image.count)
        image += lightingStarts.flatMap { [$0, 0] }

        image[Header.profile] = 0          // one profile: (count - 1) << 8 | index 0
        image[Header.option] = 0           // no L/R swap, hardware profile switching allowed
        image[Header.debounce] = debounce
        image[Header.reserved] = 0xFFFF
        image[Header.mcuIndex] = 0
        FlashBlock.seal(&image)
        return image
    }
}
