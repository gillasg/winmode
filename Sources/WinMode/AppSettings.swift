import Foundation
import ServiceManagement
import WinModeCore

/// User preferences, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let defaults = UserDefaults.standard

    @Published var autoQuitEnabled: Bool { didSet { save("autoQuit", autoQuitEnabled) } }
    @Published var dockClickEnabled: Bool { didSet { save("dockClick", dockClickEnabled) } }
    @Published var dockPreviewEnabled: Bool { didSet { save("dockPreview", dockPreviewEnabled) } }
    @Published var maximizeEnabled: Bool { didSet { save("maximize", maximizeEnabled) } }
    @Published var aeroSnapEnabled: Bool { didSet { save("aeroSnap", aeroSnapEnabled) } }
    @Published var switcherEnabled: Bool { didSet { save("switcher", switcherEnabled) } }
    @Published var gesturesEnabled: Bool { didSet { save("gestures", gesturesEnabled) } }
    @Published private(set) var autoQuitRules: AutoQuitRules

    private init() {
        func flag(_ key: String, _ fallback: Bool) -> Bool {
            UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
        }
        autoQuitEnabled = flag("autoQuit", true)
        dockClickEnabled = flag("dockClick", true)
        dockPreviewEnabled = flag("dockPreview", true)
        maximizeEnabled = flag("maximize", true)
        aeroSnapEnabled = flag("aeroSnap", true)
        switcherEnabled = flag("switcher", true)
        gesturesEnabled = flag("gestures", false)
        let stored = UserDefaults.standard.stringArray(forKey: "autoQuitExclusions")
        autoQuitRules = AutoQuitRules(userExclusions: stored ?? AutoQuitRules.defaultExclusions)
    }

    private func save(_ key: String, _ value: Bool) { defaults.set(value, forKey: key) }

    @discardableResult
    func addExclusion(_ bundleID: String) -> Bool {
        let added = autoQuitRules.add(bundleID)
        if added { defaults.set(autoQuitRules.userExclusions, forKey: "autoQuitExclusions") }
        return added
    }

    func removeExclusion(_ bundleID: String) {
        autoQuitRules.remove(bundleID)
        defaults.set(autoQuitRules.userExclusions, forKey: "autoQuitExclusions")
    }

    // MARK: Launch at login

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("WinMode: launch at login change failed: \(error.localizedDescription)")
            }
        }
    }
}
