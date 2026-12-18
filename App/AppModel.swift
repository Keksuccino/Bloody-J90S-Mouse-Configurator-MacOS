import AppKit
import IOKit.hid
import MouseKit
import Observation

/// A selectable control in the Buttons tab: one of the physical buttons or a wheel direction.
enum ControlID: Hashable, Sendable {
    case button(MouseControl)
    case wheelUp
    case wheelDown
}

enum Connection: Equatable {
    case searching
    case disconnected
    case connected(MouseState)
    /// macOS blocks access until the app is allowed under Input Monitoring.
    case needsPermission
    case failed(String)
}

/// App state: the edited configuration (saved automatically), the connected mouse and apply progress.
@MainActor @Observable
final class AppModel {
    var configuration: MouseConfiguration {
        didSet { if configuration != oldValue { store.save(configuration) } }
    }
    private(set) var connection: Connection = .searching
    private(set) var isApplying = false
    private(set) var applyProgress = 0.0
    var errorMessage: String?
    var selection: ControlID = .button(.left)

    private let store: ConfigurationStore
    private let mockDevice: Bool
    private var monitor: DeviceMonitor?
    private var refreshTask: Task<Void, Never>?

    /// `mockConnection` replaces the real device (used by the screenshot harness).
    init(store: ConfigurationStore = ConfigurationStore(), configuration: MouseConfiguration? = nil, mockConnection: Connection? = nil) {
        self.store = store
        self.mockDevice = mockConnection != nil
        self.configuration = configuration ?? store.load() ?? MouseConfiguration()
        if let mockConnection {
            connection = mockConnection
        } else {
            monitor = DeviceMonitor { [weak self] in
                Task { @MainActor in self?.scheduleRefresh() }
            }
            scheduleRefresh()
        }
    }

    var syncState: SyncState? {
        guard case .connected(let state) = connection else { return nil }
        return state.sync(with: configuration)
    }

    var isConnected: Bool {
        if case .connected = connection { return true }
        return false
    }

    /// Plug events arrive once per USB interface; collapse them into one refresh.
    func scheduleRefresh() {
        refreshTask?.cancel()
        refreshTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await refresh()
        }
    }

    func refresh() async {
        guard !mockDevice, !isApplying else { return }
        guard HIDTransport.isConnected else { connection = .disconnected; return }
        let result = await Task.detached { () -> Result<MouseState, Error> in
            Result { try MouseService.readState() }
        }.value
        switch result {
        case .success(let state): connection = .connected(state)
        case .failure(let error): connection = Self.connection(for: error)
        }
    }

    func apply() {
        guard isConnected, !isApplying else { return }
        if mockDevice { return }
        isApplying = true
        applyProgress = 0
        let configuration = configuration
        Task {
            let result = await Task.detached { () -> Result<Void, Error> in
                Result {
                    try MouseService.apply(configuration) { value in
                        Task { @MainActor [weak self] in self?.applyProgress = value }
                    }
                }
            }.value
            isApplying = false
            if case .failure(let error) = result { errorMessage = Self.message(for: error) }
            await refresh()
        }
    }

    func restoreFactory() {
        guard isConnected, !isApplying, !mockDevice else { return }
        isApplying = true
        applyProgress = 0
        Task {
            let result = await Task.detached { Result { try MouseService.restoreFactory() } }.value
            isApplying = false
            if case .failure(let error) = result { errorMessage = Self.message(for: error) }
            await refresh()
        }
    }

    /// Opens the Input Monitoring prompt (or System Settings when it was denied before).
    func requestPermission() {
        if !IOHIDRequestAccess(kIOHIDRequestTypeListenEvent),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
        scheduleRefresh()
    }

    func resetToDefaults() {
        configuration = MouseConfiguration()
    }

    func action(for control: ControlID) -> ButtonAction {
        switch control {
        case .button(let button): configuration.action(for: button)
        case .wheelUp: configuration.wheelUp
        case .wheelDown: configuration.wheelDown
        }
    }

    func setAction(_ action: ButtonAction, for control: ControlID) {
        switch control {
        case .button(let button): configuration.buttons[button] = action
        case .wheelUp: configuration.wheelUp = action
        case .wheelDown: configuration.wheelDown = action
        }
    }

    private static func connection(for error: Error) -> Connection {
        if case MouseError.openFailed(let code) = error, code == kIOReturnNotPermitted { return .needsPermission }
        if case MouseError.deviceNotFound = error { return .disconnected }
        return .failed(message(for: error))
    }

    static func message(for error: Error) -> String {
        switch error as? MouseError {
        case .unsupportedModel:
            String(localized: "This mouse model isn't supported. Mouse Configurator works with the Bloody J90S.")
        case .verificationFailed:
            String(localized: "The mouse didn't confirm the new settings. Try applying them again.")
        case .imageTooLarge:
            String(localized: "These settings don't fit into the mouse's memory.")
        default:
            String(localized: "Couldn't talk to the mouse. Try again or plug it in again.")
        }
    }

    nonisolated static func mockState(for configuration: MouseConfiguration) -> MouseState {
        let status = DeviceStatus(sensorBlockAddress: 0x2400, imageStart: 0x2600, imageEnd: 0x3E00)
        return MouseState(firmware: FirmwareInfo(modelID: 0x04E7, version: 9), status: status,
                          sensorHeader: FlashBlock.expectedHeader(configuration.sensor.block()),
                          imageHeader: FlashBlock.expectedHeader(ImageBuilder.build(configuration)),
                          brightness: configuration.brightness)
    }
}

/// Saves the configuration as JSON in Application Support.
struct ConfigurationStore: Sendable {
    let url: URL

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Mouse Configurator", isDirectory: true)
        url = base.appendingPathComponent("configuration.json")
    }

    func load() -> MouseConfiguration? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(MouseConfiguration.self, from: data)
    }

    func save(_ configuration: MouseConfiguration) {
        guard let data = try? JSONEncoder().encode(configuration) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
