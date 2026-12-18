import Foundation

/// Physical buttons of the J90S, named by position, with their key-slot index in the firmware's 24-slot
/// mouse table. The slots were confirmed on the device with a discovery image in which every slot types its
/// own letter. Bloody7 calls the buttons L, R, M, F (fire, top left), G6 (fire, top right), 1 / N / 3 (behind
/// the wheel), ← and → (left side) and G7 / G8 (right side).
/// The raw values are the keys of the saved configuration file: keep them stable.
public enum MouseControl: String, Codable, CaseIterable, Sendable {
    case left, right, middle
    case fireLeft, fireRight
    case button1, buttonN, button3
    case leftSideFront, leftSideRear, rightSideFront, rightSideRear

    public var slot: Int {
        switch self {
        case .left: 0
        case .right: 1
        case .middle: 2
        case .leftSideRear: 3
        case .leftSideFront: 4
        case .fireLeft: 6
        case .button1: 8
        case .buttonN: 9
        case .button3: 10
        case .rightSideFront: 16
        case .rightSideRear: 17
        case .fireRight: 18
        }
    }

    /// Assignment used for new configurations: standard clicks, both fire buttons as a double click (the
    /// "2-Fire" function), the buttons behind the wheel as DPI controls and both sides as back/forward.
    public var defaultAction: ButtonAction {
        switch self {
        case .left: .mouse(.left)
        case .right: .mouse(.right)
        case .middle: .mouse(.middle)
        case .leftSideRear, .rightSideRear: .mouse(.back)
        case .leftSideFront, .rightSideFront: .mouse(.forward)
        case .fireLeft, .fireRight: .doubleClick
        case .button1: .dpiUp
        case .buttonN: .dpiCycle
        case .button3: .dpiDown
        }
    }
}

/// Everything the configurator writes to the mouse.
public struct MouseConfiguration: Codable, Hashable, Sendable {
    public var buttons: [MouseControl: ButtonAction]
    public var wheelUp: ButtonAction
    public var wheelDown: ButtonAction
    public var sensor: SensorSettings
    public var lighting: LightingEffect
    /// LED brightness 0…3 (applied with command 0x11, not part of the image).
    public var brightness: UInt8
    /// Key debounce value as Bloody7 stores it ("Key response"; its default is 1).
    public var debounce: UInt16

    public init(buttons: [MouseControl: ButtonAction] = Dictionary(uniqueKeysWithValues: MouseControl.allCases.map { ($0, $0.defaultAction) }),
                wheelUp: ButtonAction = .wheelUp, wheelDown: ButtonAction = .wheelDown,
                sensor: SensorSettings = SensorSettings(), lighting: LightingEffect = .rainbow,
                brightness: UInt8 = 3, debounce: UInt16 = 1) {
        self.buttons = buttons
        self.wheelUp = wheelUp
        self.wheelDown = wheelDown
        self.sensor = sensor
        self.lighting = lighting
        self.brightness = brightness
        self.debounce = debounce
    }

    public func action(for control: MouseControl) -> ButtonAction {
        buttons[control] ?? control.defaultAction
    }
}
