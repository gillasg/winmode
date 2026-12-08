import AppKit
import Combine
import WinModeCore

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

    /// Opening WinMode.app again (Finder, Spotlight, Launchpad) brings Settings forward.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        menuBar?.showSettings()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        EventTap.shared.stop()
    }

    private func applyModules() {
        let ax = permissions.accessibilityGranted
        let modules: [(FeatureModuleKind, FeatureModule)] = [
            (.autoQuit, autoQuit), (.dockClick, dockClick), (.dockPreview, dockPreview),
            (.maximize, maximize), (.snap, aeroSnap), (.switcher, switcher), (.gestures, gestures)
        ]
        for (kind, module) in modules {
            set(module, kind.shouldRun(flags: { self.settings[$0] }, accessibilityGranted: ax))
        }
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
