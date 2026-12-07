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
    private var startY: Double?
    private var fired = false

    public init(threshold: Double = 0.12) {
        self.threshold = threshold
    }

    public mutating func feed(fingerCount: Int, averageY: Double) -> SwipeDirection? {
        guard fingerCount == 3 else {
            // Gesture ends when the finger count changes; re-arm when all fingers lift.
            if fingerCount == 0 { startY = nil; fired = false }
            else if fingerCount != 3 { startY = nil }
            return nil
        }
        guard !fired else { return nil }
        guard let start = startY else {
            startY = averageY
            return nil
        }
        let delta = averageY - start
        if delta >= threshold { fired = true; return .up }
        if delta <= -threshold { fired = true; return .down }
        return nil
    }
}
