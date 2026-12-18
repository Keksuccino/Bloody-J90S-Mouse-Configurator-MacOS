import AppKit
import MouseKit
import SwiftUI

/// Off-screen rendering for UI review (see TESTING_GUIDELINES.md). Started with
/// `--screenshot-dir <dir>`; renders every scenario into `<dir>/<name>.png` without showing a window,
/// taking focus, adding a Dock icon or touching the real mouse, then quits.
@MainActor
struct ScreenshotHarness {
    let directory: URL
    let appearance: NSAppearance.Name

    init?(arguments: [String]) {
        guard let index = arguments.firstIndex(of: "--screenshot-dir"), index + 1 < arguments.count else { return nil }
        directory = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
        appearance = arguments.contains("--dark") ? .darkAqua : .aqua
    }

    struct Scenario {
        let name: String
        let tab: Tab
        var configuration = MouseConfiguration()
        var connection: (MouseConfiguration) -> Connection = { .connected(AppModel.mockState(for: $0)) }
        var selection: ControlID = .button(.left)
    }

    static var scenarios: [Scenario] {
        var custom = MouseConfiguration()
        custom.buttons[.button1] = .key(usage: 0x06, modifiers: [.command])
        custom.buttons[.buttonN] = .media(usage: MediaKey.playPause.rawValue)
        custom.buttons[.fireLeft] = .disabled
        custom.sensor = SensorSettings(levels: [400, 1600, 6400], activeLevel: 1, reportRate: 2000)
        var solid = MouseConfiguration()
        solid.lighting = .solid(LightColor(red: 0, green: 160, blue: 130)) // not a preset: shows the custom swatch
        var breathing = MouseConfiguration()
        breathing.lighting = .breathing(LightColor(red: 40, green: 90, blue: 255), speed: 2)
        breathing.brightness = 1
        let differs: (MouseConfiguration) -> Connection = { _ in .connected(AppModel.mockState(for: MouseConfiguration(lighting: .off))) }
        return [
            Scenario(name: "buttons", tab: .buttons),
            Scenario(name: "buttons-custom", tab: .buttons, configuration: custom, connection: differs, selection: .button(.button1)),
            Scenario(name: "dpi", tab: .dpi),
            Scenario(name: "dpi-custom", tab: .dpi, configuration: custom),
            Scenario(name: "lighting-rainbow", tab: .lighting),
            Scenario(name: "lighting-solid", tab: .lighting, configuration: solid),
            Scenario(name: "lighting-breathing", tab: .lighting, configuration: breathing),
            Scenario(name: "disconnected", tab: .buttons, connection: { _ in .disconnected }),
            Scenario(name: "permission", tab: .buttons, connection: { _ in .needsPermission }),
        ]
    }

    func run() {
        let application = NSApplication.shared
        application.setActivationPolicy(.prohibited)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = ConfigurationStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("MouseConfiguratorHarness"))
        for scenario in Self.scenarios {
            let model = AppModel(store: store, configuration: scenario.configuration, mockConnection: scenario.connection(scenario.configuration))
            model.selection = scenario.selection
            render(ContentView(model: model, tab: scenario.tab), name: scenario.name)
        }
        exit(0)
    }

    private func render(_ view: ContentView, name: String) {
        let size = NSSize(width: 980, height: 820) // the Window scene's default size
        let host = NSHostingView(rootView: view.environment(\.colorScheme, appearance == .darkAqua ? .dark : .light))
        // Lets the SwiftUI `.toolbar` build a real NSToolbar on this window, like the app's Window scene does.
        host.sceneBridgingOptions = [.toolbars, .title]
        let window = HarnessWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                   backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.title = String(localized: "Mouse Configurator")
        window.contentView = host
        window.setFrame(NSRect(origin: window.frame.origin, size: size), display: false)
        // Let SwiftUI finish its layout passes (toolbar bridging happens asynchronously) before capturing.
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        // The theme frame (content view's superview) includes the titlebar and toolbar.
        let frameView = host.superview ?? host
        frameView.layoutSubtreeIfNeeded()
        if let bitmap = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) {
            frameView.cacheDisplay(in: frameView.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent("\(name).png"))
        }
        window.close()
    }
}

/// A window that can never appear on screen: every way of ordering it in is a no-op (AppKit moves titled
/// windows onto a visible screen when they are ordered in, whatever their frame says), and views render into
/// a bitmap with `cacheDisplay` instead. It reports itself as key so controls draw in their active look.
private final class HarnessWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWindow: Int) {}
    override func orderFrontRegardless() {}
    override func makeKeyAndOrderFront(_ sender: Any?) {}
}
