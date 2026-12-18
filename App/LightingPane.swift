import MouseKit
import SwiftUI

/// Lighting tab: effect, color, breathing speed and brightness, with a live preview on the drawing.
struct LightingPane: View {
    @Bindable var model: AppModel

    enum EffectKind: Hashable { case rainbow, solid, breathing, off }

    struct Preset {
        let color: LightColor
        let name: LocalizedStringKey
    }

    static let presets: [Preset] = [
        Preset(color: LightColor(red: 255, green: 40, blue: 40), name: "Red"),
        Preset(color: LightColor(red: 255, green: 140, blue: 0), name: "Orange"),
        Preset(color: LightColor(red: 255, green: 220, blue: 0), name: "Yellow"),
        Preset(color: LightColor(red: 40, green: 220, blue: 80), name: "Green"),
        Preset(color: LightColor(red: 0, green: 210, blue: 255), name: "Cyan"),
        Preset(color: LightColor(red: 40, green: 90, blue: 255), name: "Blue"),
        Preset(color: LightColor(red: 150, green: 60, blue: 255), name: "Purple"),
        Preset(color: LightColor(red: 255, green: 60, blue: 170), name: "Pink"),
        Preset(color: LightColor(red: 255, green: 255, blue: 255), name: "White"),
    ]

    private var lighting: LightingEffect { model.configuration.lighting }

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            MouseDiagram(lighting: lighting, brightness: model.configuration.brightness)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 20) {
                Card(title: "Effect") {
                    VStack(alignment: .leading, spacing: 16) {
                        Picker("Effect", selection: kind) {
                            Text("Rainbow").tag(EffectKind.rainbow)
                            Text("Solid Color").tag(EffectKind.solid)
                            Text("Breathing").tag(EffectKind.breathing)
                            Text("Off").tag(EffectKind.off)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        if kind.wrappedValue == .solid || kind.wrappedValue == .breathing {
                            colorRow
                        }
                        if case .breathing(_, let speed) = lighting {
                            HStack(spacing: 10) {
                                Text("Speed").frame(width: 70, alignment: .leading)
                                // Speed 1 is the fastest breathing, so the slider runs on 6 - speed: faster to the right.
                                Text("Slow").font(.caption).foregroundStyle(.secondary)
                                Slider(value: Binding(get: { Double(6 - speed) }, set: { setSpeed(6 - Int($0.rounded())) }), in: 1...5, step: 1)
                                Text("Fast").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Card(title: "Brightness") {
                    HStack(spacing: 10) {
                        Image(systemName: "sun.min").foregroundStyle(.secondary)
                        Slider(value: brightness, in: 0...3, step: 1) {
                            Text("Brightness")
                        }
                        .labelsHidden()
                        Image(systemName: "sun.max").foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(24)
    }

    private var colorRow: some View {
        HStack(spacing: 10) {
            Text("Color").frame(width: 70, alignment: .leading)
            ForEach(Self.presets.indices, id: \.self) { index in
                let preset = Self.presets[index]
                Button { setColor(preset.color) } label: { swatch(Color(preset.color), isSelected: currentColor == preset.color) }
                    .buttonStyle(.plain)
                    .help(Text(preset.name))
                    .accessibilityLabel(Text(preset.name))
                    .accessibilityAddTraits(currentColor == preset.color ? .isSelected : [])
            }
            // Custom color: a rainbow dot while a preset is chosen, the picked color once a custom one is set.
            let isCustom = !Self.presets.contains { $0.color == currentColor }
            Button {
                ColorPanelBridge.shared.open(with: NSColor(Color(currentColor))) { setColor(LightColor(Color(nsColor: $0))) }
            } label: {
                ZStack {
                    if isCustom {
                        swatch(Color(currentColor), isSelected: true)
                    } else {
                        swatch(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center), isSelected: false)
                    }
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 1)
                }
            }
            .buttonStyle(.plain)
            .help(Text("Custom Color"))
            .accessibilityLabel(Text("Custom Color"))
        }
    }

    private func swatch(_ fill: some ShapeStyle, isSelected: Bool) -> some View {
        Circle()
            .fill(fill)
            .frame(width: 20, height: 20)
            .overlay(Circle().strokeBorder(Color.primary.opacity(isSelected ? 0.9 : 0.15), lineWidth: isSelected ? 2 : 1))
    }

    private var currentColor: LightColor {
        switch lighting {
        case .solid(let color), .breathing(let color, _): color
        case .rainbow, .off: Self.presets[5].color
        }
    }

    private var kind: Binding<EffectKind> {
        Binding {
            switch lighting {
            case .rainbow: .rainbow
            case .solid: .solid
            case .breathing: .breathing
            case .off: .off
            }
        } set: { kind in
            switch kind {
            case .rainbow: model.configuration.lighting = .rainbow
            case .solid: model.configuration.lighting = .solid(currentColor)
            case .breathing: model.configuration.lighting = .breathing(currentColor, speed: 3)
            case .off: model.configuration.lighting = .off
            }
        }
    }

    private var brightness: Binding<Double> {
        Binding { Double(model.configuration.brightness) } set: { model.configuration.brightness = UInt8($0.rounded()) }
    }

    private func setColor(_ color: LightColor) {
        switch lighting {
        case .breathing(_, let speed): model.configuration.lighting = .breathing(color, speed: speed)
        default: model.configuration.lighting = .solid(color)
        }
    }

    private func setSpeed(_ speed: Int) {
        if case .breathing(let color, _) = lighting { model.configuration.lighting = .breathing(color, speed: speed) }
    }
}

/// Routes the shared color panel's changes to one closure; the panel needs an Objective-C target.
@MainActor
private final class ColorPanelBridge: NSObject {
    static let shared = ColorPanelBridge()
    private var onChange: ((NSColor) -> Void)?

    func open(with color: NSColor, onChange: @escaping (NSColor) -> Void) {
        let panel = NSColorPanel.shared
        self.onChange = nil
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = color
        self.onChange = onChange
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        panel.orderFront(nil)
    }

    @objc private func colorChanged(_ panel: NSColorPanel) {
        onChange?(panel.color)
    }
}
