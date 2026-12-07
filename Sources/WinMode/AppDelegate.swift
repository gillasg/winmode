import AppKit
import Combine

/// Owns every feature module and wires them to the user's settings.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = AppSettings.shared
    let permissions = PermissionMonitor()
    private var menuBar: MenuBarController?
    private var cancellables = Set<AnyCancellable>()

    private lazy var autoQuit = AutoQuitManager(settings: settings)
    private lazy var dockClick = DockClickManager()
    private lazy var dockPreview = DockPreviewManager()
    private lazy var maximize = WindowMaximizeManager()
    private lazy var aeroSnap = AeroSnapManager()
    private lazy var switcher = WindowSwitcherManager()
    private lazy var gestures = TrackpadGestureManager()

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBarController(settings: settings, permissions: permissions)
        permissions.start()

        // Re-apply module state whenever a toggle or a permission changes.
        settings.objectWillChange
            .merge(with: permissions.objectWillChange)
            .debounce(for: .milliseconds(50), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.applyModules() }
            .store(in: &cancellables)
        applyModules()

        if !permissions.accessibilityGranted {
            menuBar?.showSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        EventTap.shared.stop()
    }

    private func applyModules() {
        let ax = permissions.accessibilityGranted
        set(autoQuit, settings.autoQuitEnabled && ax)
        set(dockClick, settings.dockClickEnabled && ax)
        set(dockPreview, settings.dockPreviewEnabled && ax)
        set(maximize, settings.maximizeEnabled && ax)
        set(aeroSnap, settings.aeroSnapEnabled && ax)
        set(switcher, settings.switcherEnabled && ax)
        set(gestures, settings.gesturesEnabled && ax)
        if ax { EventTap.shared.startIfNeeded() } else { EventTap.shared.stop() }
    }

    private func set(_ module: FeatureModule, _ enabled: Bool) {
        if enabled, !module.isRunning { module.start() }
        if !enabled, module.isRunning { module.stop() }
    }
}

/// Common lifecycle for every feature.
protocol FeatureModule: AnyObject {
    var isRunning: Bool { get }
    func start()
    func stop()
}
