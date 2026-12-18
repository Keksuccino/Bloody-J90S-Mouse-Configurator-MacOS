import MouseKit
import SwiftUI

/// Buttons tab: the mouse drawing next to the list of controls with their actions.
struct ButtonsPane: View {
    @Bindable var model: AppModel
    @State private var recording: ControlID?

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(spacing: 14) {
                MouseDiagram(selection: model.selection, onSelect: { model.selection = $0 })
                Text("Click a button on the drawing or in the list to change it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: MouseDiagram.size.width)
            }
            .padding(.top, 30)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    section("Main Buttons", controls: ControlID.mainControls)
                    section("Top Buttons", controls: ControlID.topControls)
                    section("Side Buttons", controls: ControlID.sideControls)
                }
                .padding([.vertical, .trailing], 24)
            }
            .scrollIndicators(.automatic)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 24)
    }

    private func section(_ title: LocalizedStringKey, controls: [ControlID]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(Array(controls.enumerated()), id: \.element) { index, control in
                    if index > 0 { Divider().padding(.leading, 46) }
                    ControlRow(control: control, model: model, recording: $recording)
                }
            }
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator, lineWidth: 0.5))
        }
    }
}

/// One control: badge, name and the action menu (or the shortcut recorder while recording).
private struct ControlRow: View {
    let control: ControlID
    @Bindable var model: AppModel
    @Binding var recording: ControlID?

    private var isSelected: Bool { model.selection == control }

    var body: some View {
        HStack(spacing: 12) {
            ControlBadge(control: control, isSelected: isSelected)
            Text(control.title)
                .frame(maxWidth: .infinity, alignment: .leading)
            if recording == control {
                ShortcutRecorder { usage, modifiers in
                    recording = nil
                    if let usage { model.setAction(.key(usage: usage, modifiers: modifiers), for: control) }
                }
            } else {
                ActionMenu(action: model.action(for: control)) { action in
                    model.setAction(action, for: control)
                } onRecordShortcut: {
                    model.selection = control
                    recording = control
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(isSelected ? Color.accentColor.opacity(0.1) : .clear)
        .contentShape(Rectangle())
        .onTapGesture { model.selection = control }
    }
}

/// Menu that shows the current action and offers all actions the firmware supports.
struct ActionMenu: View {
    let action: ButtonAction
    let onChange: (ButtonAction) -> Void
    let onRecordShortcut: () -> Void

    var body: some View {
        Menu {
            Section("Mouse") {
                item(.mouse(.left)); item(.mouse(.right)); item(.mouse(.middle))
                item(.mouse(.back)); item(.mouse(.forward)); item(.doubleClick)
            }
            Section("Scroll") { item(.wheelUp); item(.wheelDown) }
            Section("DPI") { item(.dpiUp); item(.dpiDown); item(.dpiCycle) }
            Section("Keyboard") {
                Button { onRecordShortcut() } label: { Label("Record Keyboard Shortcut", systemImage: "keyboard") }
            }
            Section("Media") {
                ForEach(MediaKey.allCases) { key in item(.media(usage: key.rawValue)) }
            }
            Divider()
            item(.disabled)
        } label: {
            Label(action.title, systemImage: action.symbol)
                .labelStyle(.titleAndIcon)
        }
        .menuStyle(.button)
        .fixedSize()
        .frame(minWidth: 190, alignment: .trailing)
        .accessibilityLabel(Text("Action"))
        .accessibilityValue(Text(action.title))
    }

    private func item(_ option: ButtonAction) -> some View {
        Button { onChange(option) } label: {
            if option == action {
                Label(option.title, systemImage: "checkmark")
            } else {
                Label(option.title, systemImage: option.symbol)
            }
        }
    }
}

/// Captures the next key press (with modifiers) and reports it; Escape cancels.
/// A modifier pressed and released on its own (no other key in between) is recorded as the key itself.
struct ShortcutRecorder: View {
    let onFinish: (UInt8?, KeyModifiers) -> Void
    @State private var monitor: Any?
    @State private var heldModifiers: KeyModifiers = []
    /// Last modifier key pressed and every modifier held since, for recording a modifier on its own.
    @State private var lastModifierKey: UInt8?
    @State private var modifiersSinceStart: KeyModifiers = []

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "record.circle")
                .foregroundStyle(.red)
                .symbolEffect(.pulse)
            Text(heldModifiers.isEmpty ? String(localized: "Press a key combination") : KeyNames.modifierSymbols(heldModifiers))
                .monospacedDigit()
            Button("Cancel") { finish(nil, []) }
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color.red.opacity(0.08), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.red.opacity(0.35), lineWidth: 1))
        .onAppear(perform: start)
        .onDisappear(perform: stop)
    }

    private func start() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            let modifiers = KeyNames.modifiers(from: event.modifierFlags)
            if event.type == .flagsChanged {
                heldModifiers = modifiers
                if let usage = KeyNames.modifierUsageForKeyCode[event.keyCode], modifiers.contains(KeyNames.modifier(forUsage: usage)) {
                    lastModifierKey = usage
                    modifiersSinceStart.formUnion(modifiers)
                } else if modifiers.isEmpty, let usage = lastModifierKey {
                    finish(usage, modifiersSinceStart.subtracting(KeyNames.modifier(forUsage: usage)))
                }
                return nil
            }
            if event.keyCode == 0x35, modifiers.isEmpty {
                finish(nil, [])
            } else if let usage = KeyNames.usageForKeyCode[event.keyCode] {
                finish(usage, modifiers)
            }
            return nil
        }
    }

    private func finish(_ usage: UInt8?, _ modifiers: KeyModifiers) {
        stop()
        onFinish(usage, modifiers)
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
