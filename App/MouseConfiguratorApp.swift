import AppKit
import MouseKit
import SwiftUI

@main
enum Main {
    static func main() {
        if let harness = ScreenshotHarness(arguments: CommandLine.arguments) {
            harness.run()
        } else {
            MouseConfiguratorApp.main()
        }
    }
}

struct MouseConfiguratorApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Mouse Configurator", id: "main") {
            ContentView(model: model)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.scheduleRefresh()
                }
        }
        .defaultSize(width: 980, height: 820)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .toolbar) {
                Button("Refresh Mouse Status") { model.scheduleRefresh() }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}
