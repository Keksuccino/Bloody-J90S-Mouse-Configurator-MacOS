import MouseKit
import SwiftUI

/// Top view of the J90S drawn with SwiftUI shapes. Buttons are clickable and show the current selection;
/// the outline can show the lighting effect as a colored edge.
struct MouseDiagram: View {
    var selection: ControlID?
    var onSelect: ((ControlID) -> Void)?
    var lighting: LightingEffect?
    var brightness: UInt8 = 3

    nonisolated static let size = CGSize(width: 240, height: 340)

    var body: some View {
        ZStack {
            body(shape: MouseBodyShape())
            ForEach(Self.regions, id: \.id) { region in
                regionView(region)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func body(shape: MouseBodyShape) -> some View {
        let fill = LinearGradient(colors: [Color(white: 0.24), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
        ZStack {
            shape.fill(fill)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
            if let lighting {
                LightingStroke(effect: lighting, brightness: brightness)
                    .mask(shape.stroke(lineWidth: 5))
            } else {
                shape.stroke(Color.white.opacity(0.12), lineWidth: 1)
            }
            // Short center line behind the button channel.
            Path { path in
                path.move(to: CGPoint(x: 120, y: 172))
                path.addLine(to: CGPoint(x: 120, y: 196))
            }
            .stroke(Color.white.opacity(0.1), lineWidth: 1)
        }
    }

    private func regionView(_ region: Region) -> some View {
        let isSelected = selection == region.id
        let idleFill: Color = switch region.style {
        case .surface: Color.white.opacity(0.001) // keeps the area hit-testable
        case .control: Color.white.opacity(0.1)
        case .side: Color(white: 0.3)
        }
        return ZStack {
            region.shape.fill(isSelected ? Color.accentColor.opacity(region.style == .surface ? 0.55 : 1) : idleFill)
            region.shape.stroke(isSelected ? Color.accentColor : Color.white.opacity(region.style == .surface ? 0.12 : 0.25),
                                lineWidth: isSelected ? 1.5 : 0.75)
            if let badge = region.id.badge {
                badge
                    .font(.system(size: region.style == .surface ? 15 : 9, weight: .bold, design: .rounded))
                    .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.75))
                    .position(region.labelPoint)
            }
        }
        .contentShape(region.shape)
        .onTapGesture { onSelect?(region.id) }
        .help(region.id.title)
        .allowsHitTesting(onSelect != nil)
        .accessibilityElement()
        .accessibilityLabel(region.id.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onSelect?(region.id) }
    }

    struct Region {
        enum Style { case surface, control, side }
        let id: ControlID
        let shape: AnyShape
        let labelPoint: CGPoint
        var style = Style.control
    }

    private static func pill(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> AnyShape {
        AnyShape(PillShape(rect: CGRect(x: x, y: y, width: width, height: height)))
    }

    /// The fire buttons sit at the outer front corners of the top, cut out of the main buttons.
    nonisolated static let fireRight = CGRect(x: 181, y: 50, width: 14, height: 40)
    nonisolated static let fireLeft = mirrored(fireRight)

    /// The same rectangle on the other half of the drawing.
    nonisolated static func mirrored(_ rect: CGRect) -> CGRect {
        CGRect(x: size.width - rect.maxX, y: rect.minY, width: rect.width, height: rect.height)
    }

    /// Side buttons stick out of both flanks a little so they read in a top view.
    private static let leftSideFront = CGRect(x: 24, y: 170, width: 16, height: 40)
    private static let leftSideRear = CGRect(x: 26, y: 214, width: 16, height: 40)

    static let regions: [Region] = [
        Region(id: .button(.left), shape: AnyShape(MainButtonShape(isLeft: true)), labelPoint: CGPoint(x: 86, y: 80), style: .surface),
        Region(id: .button(.right), shape: AnyShape(MainButtonShape(isLeft: false)), labelPoint: CGPoint(x: 154, y: 80), style: .surface),
        Region(id: .wheelUp, shape: pill(110, 18, 20, 14), labelPoint: CGPoint(x: 120, y: 25)),
        Region(id: .button(.middle), shape: pill(109, 36, 22, 44), labelPoint: CGPoint(x: 120, y: 58)),
        Region(id: .wheelDown, shape: pill(110, 84, 20, 14), labelPoint: CGPoint(x: 120, y: 91)),
        Region(id: .button(.button1), shape: pill(108, 106, 24, 16), labelPoint: CGPoint(x: 120, y: 114)),
        Region(id: .button(.buttonN), shape: pill(108, 126, 24, 16), labelPoint: CGPoint(x: 120, y: 134)),
        Region(id: .button(.button3), shape: pill(108, 146, 24, 16), labelPoint: CGPoint(x: 120, y: 154)),
        Region(id: .button(.fireLeft), shape: AnyShape(PillShape(rect: fireLeft)), labelPoint: .zero),
        Region(id: .button(.fireRight), shape: AnyShape(PillShape(rect: fireRight)), labelPoint: .zero),
        Region(id: .button(.leftSideFront), shape: AnyShape(PillShape(rect: leftSideFront)), labelPoint: .zero, style: .side),
        Region(id: .button(.leftSideRear), shape: AnyShape(PillShape(rect: leftSideRear)), labelPoint: .zero, style: .side),
        Region(id: .button(.rightSideFront), shape: AnyShape(PillShape(rect: mirrored(leftSideFront))), labelPoint: .zero, style: .side),
        Region(id: .button(.rightSideRear), shape: AnyShape(PillShape(rect: mirrored(leftSideRear))), labelPoint: .zero, style: .side),
    ]

    /// Center of a control's area in drawing coordinates.
    static func center(of control: ControlID) -> CGPoint? {
        guard let region = regions.first(where: { $0.id == control }) else { return nil }
        let bounds = region.shape.path(in: CGRect(origin: .zero, size: size)).boundingRect
        return CGPoint(x: bounds.midX, y: bounds.midY)
    }
}

/// Mouse outline: wide front, slight waist, rounded back.
struct MouseBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 120, y: 6))
        path.addCurve(to: CGPoint(x: 210, y: 110), control1: CGPoint(x: 176, y: 6), control2: CGPoint(x: 212, y: 40))
        path.addCurve(to: CGPoint(x: 202, y: 230), control1: CGPoint(x: 208, y: 160), control2: CGPoint(x: 198, y: 190))
        path.addCurve(to: CGPoint(x: 120, y: 334), control1: CGPoint(x: 208, y: 300), control2: CGPoint(x: 172, y: 334))
        path.addCurve(to: CGPoint(x: 38, y: 230), control1: CGPoint(x: 68, y: 334), control2: CGPoint(x: 32, y: 300))
        path.addCurve(to: CGPoint(x: 30, y: 110), control1: CGPoint(x: 42, y: 190), control2: CGPoint(x: 32, y: 160))
        path.addCurve(to: CGPoint(x: 120, y: 6), control1: CGPoint(x: 28, y: 40), control2: CGPoint(x: 64, y: 6))
        path.closeSubpath()
        return path
    }
}

/// One of the two main buttons: from the front edge back to the curved seam, with a straight inner edge
/// that leaves a channel for the wheel and the 1/N/3 buttons, and a cutout around the fire button.
struct MainButtonShape: Shape {
    var isLeft: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 136, y: 9))
        path.addCurve(to: CGPoint(x: 207, y: 110), control1: CGPoint(x: 182, y: 12), control2: CGPoint(x: 209, y: 46))
        path.addLine(to: CGPoint(x: 206, y: 142))
        path.addQuadCurve(to: CGPoint(x: 136, y: 168), control: CGPoint(x: 184, y: 164))
        path.closeSubpath()
        let gap = MouseDiagram.fireRight.insetBy(dx: -3, dy: -3)
        path = path.subtracting(Path(roundedRect: gap, cornerRadius: gap.width / 2))
        guard isLeft else { return path }
        return path.applying(CGAffineTransform(translationX: MouseDiagram.size.width, y: 0).scaledBy(x: -1, y: 1))
    }
}

struct PillShape: Shape {
    var rect: CGRect

    func path(in _: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2)
    }
}

/// Animated fill that previews a lighting effect (used through a stroke mask on the mouse outline).
struct LightingStroke: View {
    var effect: LightingEffect
    var brightness: UInt8

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isAnimated)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            content(time: time)
                .opacity(brightness == 0 ? 0.15 : 0.35 + 0.65 * Double(brightness) / 3)
        }
    }

    private var isAnimated: Bool {
        switch effect {
        case .rainbow, .breathing: true
        case .solid, .off: false
        }
    }

    @ViewBuilder
    private func content(time: TimeInterval) -> some View {
        switch effect {
        case .rainbow:
            AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center,
                            angle: .degrees(time.truncatingRemainder(dividingBy: 4) / 4 * 360))
        case .solid(let color):
            Color(color)
        case .breathing(let color, let speed):
            // Same cycle as on the mouse. The LED curve is squared for the eye; the screen needs the plain one.
            let cycle = LightingEffect.breathingCycle(speed: speed)
            Color(color).opacity(LightingEffect.breathingLevel(phase: time.truncatingRemainder(dividingBy: cycle) / cycle).squareRoot())
        case .off:
            Color.white.opacity(0.08)
        }
    }
}
