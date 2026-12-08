import Foundation

/// Direction of a recognised three-finger vertical swipe.
public enum SwipeDirection: Equatable, Sendable {
    case up
    case down
}

/// State machine behind the three-finger "Show Desktop" gesture.
///
/// - Swipe down while windows are visible: hide them and remember exactly which ones.
/// - Swipe up while the desktop is shown: restore exactly the remembered windows.
/// - Swipe up otherwise: let macOS handle it (Mission Control).
public struct ShowDesktopStateMachine<Key: Hashable> {
    public enum State: Equatable {
        case normal
        case desktopShown(hidden: [Key])
    }

    public enum Action: Equatable {
        case hide([Key])
        case restore([Key])
        case passThrough
        case none
    }

    public private(set) var state: State = .normal

    public init() {}

    public var isDesktopShown: Bool {
        if case .desktopShown = state { return true }
        return false
    }

    /// The set recorded when the desktop was shown; empty in every other state.
    public var hiddenKeys: [Key] {
        if case .desktopShown(let hidden) = state { return hidden }
        return []
    }

    public mutating func handle(_ swipe: SwipeDirection, visibleWindows: [Key]) -> Action {
        switch (state, swipe) {
        case (.normal, .down):
            var seen = Set<Key>()
            let unique = visibleWindows.filter { seen.insert($0).inserted }
            guard !unique.isEmpty else { return .none }
            state = .desktopShown(hidden: unique)
            return .hide(unique)
        case (.normal, .up):
            return .passThrough
        case (.desktopShown, .down):
            return .none
        case (.desktopShown(let hidden), .up):
            state = .normal
            return .restore(hidden)
        }
    }

    /// Call when the user brings a window back by other means (Dock click, app switch);
    /// the remembered set is then stale and must not be restored later.
    public mutating func reset() {
        state = .normal
    }
}

/// Turns raw multitouch frames into discrete three-finger vertical swipes.
/// `y` is the average normalised finger position where 0 is the bottom of the pad.
public struct ThreeFingerSwipeRecognizer: Sendable {
    public var threshold: Double
    /// A swipe that takes longer than this is treated as a slow scroll, not a gesture.
    public var maximumDuration: TimeInterval
    /// Ignore a new gesture that starts right after the previous one fired.
    public var cooldown: TimeInterval

    private var startY: Double?
    private var startTime: TimeInterval?
    private var firedAt: TimeInterval?
    private var fired = false

    public init(threshold: Double = 0.12, maximumDuration: TimeInterval = 0.9,
                cooldown: TimeInterval = 0.35) {
        self.threshold = threshold
        self.maximumDuration = maximumDuration
        self.cooldown = cooldown
    }

    public mutating func reset() {
        startY = nil
        startTime = nil
        firedAt = nil
        fired = false
    }

    public mutating func feed(fingerCount: Int, averageY: Double,
                              timestamp: TimeInterval = 0) -> SwipeDirection? {
        guard fingerCount == 3 else {
            // The gesture ends when the finger count changes; re-arm once all fingers lift.
            startY = nil
            startTime = nil
            if fingerCount == 0 { fired = false }
            return nil
        }
        guard !fired else { return nil }
        if let firedAt, timestamp > firedAt, timestamp - firedAt < cooldown {
            startY = nil
            startTime = nil
            return nil
        }
        guard let start = startY, let startedAt = startTime else {
            startY = averageY
            startTime = timestamp
            return nil
        }
        if timestamp > startedAt, timestamp - startedAt > maximumDuration {
            // Too slow to be a swipe: restart measuring from here without firing.
            startY = averageY
            startTime = timestamp
            return nil
        }
        let delta = averageY - start
        if delta >= threshold {
            fired = true
            firedAt = timestamp
            return .up
        }
        if delta <= -threshold {
            fired = true
            firedAt = timestamp
            return .down
        }
        return nil
    }
}
