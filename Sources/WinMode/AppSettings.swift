import Foundation
import ServiceManagement
import WinModeCore

/// User preferences, persisted in UserDefaults. Changes publish immediately so
/// feature modules start, stop or change behaviour without a restart.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let store: FeatureFlagStore
    private var defaults: UserDefaults { store.defaults }

    @Published private(set) var flags: [FeatureFlag: Bool]
    @Published private(set) var autoQuitRules: AutoQuitRules

    init(defaults: UserDefaults = .standard) {
        store = FeatureFlagStore(defaults: defaults)
        flags = store.snapshot()
        let stored = defaults.stringArray(forKey: "autoQuitExclusions")
        autoQuitRules = AutoQuitRules(userExclusions: stored ?? AutoQuitRules.defaultExclusions)
    }

    subscript(flag: FeatureFlag) -> Bool {
        get { flags[flag] ?? flag.defaultValue }
        set {
            store.set(flag, newValue)
            flags[flag] = newValue
        }
    }

    /// The flag and every flag it depends on are on.
    func isActive(_ flag: FeatureFlag) -> Bool {
        self[flag] && (flag.parent.map(isActive) ?? true)
    }

    func resetToDefaults() {
        store.resetAll()
        flags = store.snapshot()
        defaults.removeObject(forKey: "autoQuitExclusions")
        autoQuitRules = AutoQuitRules(userExclusions: AutoQuitRules.defaultExclusions)
    }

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

    /// True when macOS still runs its own three-finger vertical gesture, which would
    /// fight the three-finger Show Desktop.
    var threeFingerTrackpadConflict: Bool {
        let domains = ["com.apple.AppleMultitouchTrackpad",
                       "com.apple.driver.AppleBluetoothMultitouch.trackpad"]
        let values: [Int?] = domains.map { domain in
            CFPreferencesAppSynchronize(domain as CFString)
            let raw = CFPreferencesCopyAppValue(
                TrackpadGestureConflict.verticalSwipePreference as CFString, domain as CFString)
            return (raw as? NSNumber)?.intValue
        }
        return TrackpadGestureConflict.hasThreeFingerVerticalConflict(values)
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
