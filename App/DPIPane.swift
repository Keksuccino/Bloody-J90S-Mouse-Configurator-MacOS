import MouseKit
import SwiftUI

/// DPI tab: up to five levels, the level active after applying, and the report rate.
struct DPIPane: View {
    @Bindable var model: AppModel
    var showButtons: () -> Void

    private var sensor: SensorSettings { model.configuration.sensor }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Card(title: "DPI Levels") {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Number of Levels")
                        Spacer()
                        Picker("Number of Levels", selection: levelCount) {
                            ForEach(1...SensorSettings.maximumLevels, id: \.self) { Text("\($0)").tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    Divider()
                    ForEach(0..<sensor.levels.count, id: \.self) { index in
                        LevelRow(index: index, value: level(index), isActive: sensor.activeLevel == index) {
                            model.configuration.sensor.activeLevel = index
                        }
                    }
                    Text("The level marked with a filled dot is active right after applying.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Card(title: "Report Rate") {
                HStack {
                    Text("How often the mouse reports its position")
                    Spacer()
                    Picker("Report Rate", selection: $model.configuration.sensor.reportRate) {
                        ForEach(SensorSettings.reportRates, id: \.self) { Text("\($0) Hz").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }

            HStack(spacing: 10) {
                Image(systemName: "lightbulb")
                    .foregroundStyle(.yellow)
                Text("Switch levels on the mouse with buttons set to DPI Up, DPI Down or Cycle DPI.")
                    .foregroundStyle(.secondary)
                Button("Show Buttons", action: showButtons)
                    .buttonStyle(.link)
            }
            .font(.callout)
            Spacer(minLength: 0)
        }
        .padding(24)
    }

    private var levelCount: Binding<Int> {
        Binding {
            sensor.levels.count
        } set: { count in
            var levels = sensor.levels
            let defaults = SensorSettings().levels
            while levels.count < count { levels.append(defaults[min(levels.count, defaults.count - 1)]) }
            model.configuration.sensor.levels = Array(levels.prefix(count))
            model.configuration.sensor.activeLevel = min(sensor.activeLevel, count - 1)
        }
    }

    private func level(_ index: Int) -> Binding<Int> {
        Binding {
            sensor.levels[index]
        } set: { value in
            let step = SensorSettings.cpiStep
            let clamped = min(max(value, SensorSettings.minimumCPI), SensorSettings.maximumCPI)
            model.configuration.sensor.levels[index] = (clamped + step / 2) / step * step
        }
    }
}

private struct LevelRow: View {
    let index: Int
    @Binding var value: Int
    let isActive: Bool
    let activate: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button(action: activate) {
                Image(systemName: isActive ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(Text("Make this level active after applying"))
            .accessibilityLabel(Text("Level \(index + 1) active after applying"))
            .accessibilityAddTraits(isActive ? .isSelected : [])

            Text("Level \(index + 1)")
                .frame(width: 64, alignment: .leading)
            // No `step:` here: a stepped slider draws a tick for each of its 80 positions. The binding rounds instead.
            Slider(value: Binding(get: { Double(value) }, set: { value = Int($0) }),
                   in: Double(SensorSettings.minimumCPI)...Double(SensorSettings.maximumCPI)) {
                Text("Level \(index + 1)")
            }
            .labelsHidden()
            HStack(spacing: 4) {
                TextField("DPI", value: $value, format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 64)
                Text("DPI").foregroundStyle(.secondary)
            }
        }
    }
}

/// Rounded panel with a title, shared by the DPI and Lighting tabs.
struct Card<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator, lineWidth: 0.5))
        }
    }
}
