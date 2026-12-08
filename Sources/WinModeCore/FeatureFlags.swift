import Foundation

/// Every individually switchable WinMode behaviour.
public enum FeatureFlag: String, CaseIterable, Identifiable, Sendable {
    case autoQuit
    case dockClick
    case dockPreview
    case dockPreviewThumbnails
    case dockPreviewQuickActions
    case maximize
    case aeroSnap          // drag to edges/corners
    case keyboardSnap      // Control-Option shortcuts
    case switcher
    case gestures

    public var id: String { rawValue }

    /// UserDefaults key. Kept identical to the raw value so existing preferences carry over.
    public var key: String { rawValue }

    public var defaultValue: Bool {
        switch self {
        case .gestures: false // overlaps the system Mission Control swipe, so opt-in
        default: true
        }
    }

    /// The flag this one refines; it only has an effect while its parent is on.
    public var parent: FeatureFlag? {
        switch self {
        case .dockPreviewThumbnails, .dockPreviewQuickActions: .dockPreview
        default: nil
        }
    }
}

/// Reads and writes feature flags in a UserDefaults suite.
public struct FeatureFlagStore {
    public let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func isEnabled(_ flag: FeatureFlag) -> Bool {
        defaults.object(forKey: flag.key) as? Bool ?? flag.defaultValue
    }

    public func set(_ flag: FeatureFlag, _ value: Bool) {
        defaults.set(value, forKey: flag.key)
    }

    /// Effective state: the flag is on, its parent (if any) is on.
    public func isActive(_ flag: FeatureFlag) -> Bool {
        isEnabled(flag) && (flag.parent.map(isActive) ?? true)
    }

    public func resetAll() {
        FeatureFlag.allCases.forEach { defaults.removeObject(forKey: $0.key) }
    }

    public func snapshot() -> [FeatureFlag: Bool] {
        Dictionary(uniqueKeysWithValues: FeatureFlag.allCases.map { ($0, isEnabled($0)) })
    }
}

/// Which feature modules should be running for a given flag state.
public enum FeatureModuleKind: CaseIterable, Sendable {
    case autoQuit, dockClick, dockPreview, maximize, snap, switcher, gestures

    public func shouldRun(flags: (FeatureFlag) -> Bool, accessibilityGranted: Bool) -> Bool {
        guard accessibilityGranted else { return false }
        switch self {
        case .autoQuit: return flags(.autoQuit)
        case .dockClick: return flags(.dockClick)
        case .dockPreview: return flags(.dockPreview)
        case .maximize: return flags(.maximize)
        case .snap: return flags(.aeroSnap) || flags(.keyboardSnap)
        case .switcher: return flags(.switcher)
        case .gestures: return flags(.gestures)
        }
    }
}
