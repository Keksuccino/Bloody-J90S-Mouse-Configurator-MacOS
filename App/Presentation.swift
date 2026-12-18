import MouseKit
import SwiftUI

extension ButtonAction {
    var title: String {
        switch self {
        case .disabled: String(localized: "Disabled")
        case .mouse(.left): String(localized: "Left Click")
        case .mouse(.right): String(localized: "Right Click")
        case .mouse(.middle): String(localized: "Middle Click")
        case .mouse(.back): String(localized: "Back")
        case .mouse(.forward): String(localized: "Forward")
        case .doubleClick: String(localized: "Double Click")
        case .wheelUp: String(localized: "Scroll Up")
        case .wheelDown: String(localized: "Scroll Down")
        case .key(let usage, let modifiers): KeyNames.shortcutLabel(usage: usage, modifiers: modifiers)
        case .media(let usage): MediaKey(rawValue: usage).map { String(localized: $0.title) } ?? String(localized: "Media Key")
        case .dpiCycle: String(localized: "Cycle DPI")
        case .dpiUp: String(localized: "DPI Up")
        case .dpiDown: String(localized: "DPI Down")
        case .lightingNext: String(localized: "Next Lighting Mode")
        }
    }

    var symbol: String {
        switch self {
        case .disabled: "nosign"
        case .mouse(.left), .mouse(.right), .mouse(.middle): "computermouse"
        case .mouse(.back): "chevron.backward.circle"
        case .mouse(.forward): "chevron.forward.circle"
        case .doubleClick: "cursorarrow.click.2"
        case .wheelUp: "arrow.up.circle"
        case .wheelDown: "arrow.down.circle"
        case .key: "keyboard"
        case .media(let usage): MediaKey(rawValue: usage)?.symbol ?? "music.note"
        case .dpiCycle: "arrow.triangle.2.circlepath"
        case .dpiUp: "plus.magnifyingglass"
        case .dpiDown: "minus.magnifyingglass"
        case .lightingNext: "lightbulb"
        }
    }

    var isKeyboardShortcut: Bool {
        if case .key = self { return true }
        return false
    }
}

extension ControlID {
    var title: String {
        switch self {
        case .button(.left): String(localized: "Left Button")
        case .button(.right): String(localized: "Right Button")
        case .button(.middle): String(localized: "Wheel Click")
        case .wheelUp: String(localized: "Wheel Up")
        case .wheelDown: String(localized: "Wheel Down")
        case .button(.fireLeft): String(localized: "Left Fire Button")
        case .button(.fireRight): String(localized: "Right Fire Button")
        case .button(.button1): String(localized: "Button 1")
        case .button(.buttonN): String(localized: "Button N")
        case .button(.button3): String(localized: "Button 3")
        case .button(.leftSideFront): String(localized: "Left Front Side Button")
        case .button(.leftSideRear): String(localized: "Left Rear Side Button")
        case .button(.rightSideFront): String(localized: "Right Front Side Button")
        case .button(.rightSideRear): String(localized: "Right Rear Side Button")
        }
    }

    /// Mark printed on the mouse drawing and in the list. Buttons without one (fire and side buttons) are
    /// shown by position instead, with `MouseLocator`.
    var badge: Text? {
        switch self {
        case .button(.left): Text(verbatim: "L")
        case .button(.right): Text(verbatim: "R")
        case .button(.middle): Text(verbatim: "M")
        case .wheelUp: Text(Image(systemName: "arrow.up"))
        case .wheelDown: Text(Image(systemName: "arrow.down"))
        case .button(.button1): Text(verbatim: "1")
        case .button(.buttonN): Text(verbatim: "N")
        case .button(.button3): Text(verbatim: "3")
        case .button(.fireLeft), .button(.fireRight), .button(.leftSideFront), .button(.leftSideRear),
             .button(.rightSideFront), .button(.rightSideRear): nil
        }
    }

    static let mainControls: [ControlID] = [.button(.left), .button(.right), .button(.middle), .wheelUp, .wheelDown]
    static let topControls: [ControlID] = [.button(.fireLeft), .button(.fireRight), .button(.button1), .button(.buttonN), .button(.button3)]
    static let sideControls: [ControlID] = [.button(.leftSideFront), .button(.leftSideRear), .button(.rightSideFront), .button(.rightSideRear)]
}

/// The list badge of a control: its letter, or a small mouse outline with a dot where the button sits.
struct ControlBadge: View {
    let control: ControlID
    let isSelected: Bool

    var body: some View {
        Group {
            if let badge = control.badge {
                badge.font(.system(size: 12, weight: .bold, design: .rounded))
            } else {
                MouseLocator(control: control)
            }
        }
        .frame(width: 24, height: 24)
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .background(isSelected ? Color.accentColor : Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// Tiny version of the mouse drawing's outline with a dot at the control's position.
struct MouseLocator: View {
    let control: ControlID

    var body: some View {
        Canvas { context, size in
            let scale = (size.height - 5) / MouseDiagram.size.height
            let origin = CGPoint(x: (size.width - MouseDiagram.size.width * scale) / 2, y: 2.5)
            let transform = CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: scale, y: scale)
            let outline = MouseBodyShape().path(in: CGRect(origin: .zero, size: MouseDiagram.size)).applying(transform)
            context.stroke(outline, with: .foreground, lineWidth: 1.1)
            guard let center = MouseDiagram.center(of: control) else { return }
            let dot = center.applying(transform)
            context.fill(Path(ellipseIn: CGRect(x: dot.x - 2.4, y: dot.y - 2.4, width: 4.8, height: 4.8)), with: .foreground)
        }
        .accessibilityHidden(true)
    }
}

extension Color {
    init(_ color: LightColor) {
        self.init(.sRGB, red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
    }
}

extension LightColor {
    init(_ color: Color) {
        let resolved = NSColor(color).usingColorSpace(.sRGB) ?? .black
        self.init(red: UInt8((resolved.redComponent * 255).rounded()), green: UInt8((resolved.greenComponent * 255).rounded()),
                  blue: UInt8((resolved.blueComponent * 255).rounded()))
    }
}
