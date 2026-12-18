import MouseKit
import SwiftUI

enum Tab: String, CaseIterable, Hashable {
    case buttons, dpi, lighting

    var title: LocalizedStringKey {
        switch self {
        case .buttons: "Buttons"
        case .dpi: "DPI"
        case .lighting: "Lighting"
        }
    }
}

struct ContentView: View {
    @Bindable var model: AppModel
    @State var tab: Tab = .buttons
    @State private var confirmFactoryReset = false
    @State private var confirmResetSettings = false

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch tab {
                case .buttons: ButtonsPane(model: model)
                case .dpi: DPIPane(model: model) { tab = .buttons }
                case .lighting: LightingPane(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Divider()
            statusBar
        }
        .frame(minWidth: 860, minHeight: 600)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Section", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)
            }
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .confirmationDialog("Restore the mouse's factory settings?", isPresented: $confirmFactoryReset) {
            Button("Restore Factory Settings", role: .destructive) { model.restoreFactory() }
        } message: {
            Text("This removes your buttons, DPI levels and lighting from the mouse. They stay saved in this app, so you can apply them again later.")
        }
        .confirmationDialog("Reset all settings in this app?", isPresented: $confirmResetSettings) {
            Button("Reset Settings", role: .destructive) { model.resetToDefaults() }
        } message: {
            Text("Buttons, DPI levels and lighting go back to their defaults. The mouse keeps its settings until you apply.")
        }
    }

    private var statusBar: some View {
        HStack(spacing: 14) {
            connectionLabel
            Spacer()
            Menu {
                Button("Reset Settings to Defaults") { confirmResetSettings = true }
                Button("Restore Factory Settings on Mouse") { confirmFactoryReset = true }
                    .disabled(!model.isConnected || model.isApplying)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Text("More Options"))
            .accessibilityLabel(Text("More Options"))

            if model.isApplying {
                HStack(spacing: 8) {
                    ProgressView(value: model.applyProgress)
                        .frame(width: 120)
                    Text(model.applyProgress, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            Button {
                model.apply()
            } label: {
                Text("Apply to Mouse").frame(minWidth: 110)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!model.isConnected || model.isApplying || model.syncState == .inSync)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var connectionLabel: some View {
        switch model.connection {
        case .searching:
            status(symbol: "circle.dotted", color: .secondary, title: "Looking for the mouse")
        case .disconnected:
            status(symbol: "cable.connector.slash", color: .secondary, title: "Connect your Bloody J90S with its USB cable")
        case .needsPermission:
            HStack(spacing: 10) {
                status(symbol: "lock.fill", color: .orange, title: "Allow Mouse Configurator under Input Monitoring")
                Button("Open Settings") { model.requestPermission() }
            }
        case .failed(let message):
            HStack(spacing: 10) {
                Label { Text(message) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                Button("Try Again") { model.scheduleRefresh() }
            }
        case .connected:
            switch model.syncState {
            case .inSync?:
                status(symbol: "checkmark.circle.fill", color: .green, title: "Bloody J90S · Settings are saved on the mouse")
            case .factory?:
                status(symbol: "circle.fill", color: .orange, title: "Bloody J90S · Still on factory settings")
            default:
                status(symbol: "circle.fill", color: .orange, title: "Bloody J90S · Changes not applied yet")
            }
        }
    }

    private func status(symbol: String, color: Color, title: LocalizedStringKey) -> some View {
        Label { Text(title) } icon: { Image(systemName: symbol).foregroundStyle(color) }
            .foregroundStyle(.primary)
    }
}
