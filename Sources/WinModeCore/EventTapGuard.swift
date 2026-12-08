import Foundation

/// Circuit breaker for the session event tap.
///
/// macOS disables an event tap that takes too long to answer with `.tapDisabledByTimeout`.
/// Re-enabling it on every notification can trap the machine in a death spiral: each answer
/// is slow, so the tap is disabled again immediately, and the user's mouse and keyboard
/// stutter along with it. This guard remembers recent timeouts and stops re-enabling the
/// tap once they cluster, leaving a quiet window before it is allowed back.
public struct EventTapGuard {
    public enum Action: Equatable, Sendable {
        /// The tap may be re-enabled straight away.
        case reenable
        /// Too many timeouts too quickly: leave the tap disabled.
        case suppress
    }

    /// Number of timeouts inside `window` that trip the breaker.
    public let limit: Int
    /// Rolling window used to spot a timeout storm.
    public let window: TimeInterval
    /// Quiet period the breaker waits before it lets the tap come back.
    public let cooldown: TimeInterval

    private var timeouts: [TimeInterval] = []
    private var trippedAt: TimeInterval?

    public init(limit: Int = 3, window: TimeInterval = 10, cooldown: TimeInterval = 10) {
        precondition(limit >= 1, "limit must allow at least one timeout")
        self.limit = limit
        self.window = window
        self.cooldown = cooldown
    }

    /// True while the breaker is holding the tap disabled.
    public var isTripped: Bool { trippedAt != nil }

    /// Records a `.tapDisabledByTimeout` notification received at `now` and decides whether
    /// the tap may be re-enabled.
    public mutating func recordTimeout(at now: TimeInterval) -> Action {
        if let trippedAt {
            return now - trippedAt >= cooldown ? reopen() : .suppress
        }
        timeouts.append(now)
        timeouts.removeAll { $0 <= now - window }
        guard timeouts.count >= limit else { return .reenable }
        self.trippedAt = now
        return .suppress
    }

    /// Called when the breaker's cooldown timer fires. Reopens the breaker once the quiet
    /// period has elapsed, which is what lets the tap be re-enabled again.
    public mutating func retry(at now: TimeInterval) -> Action {
        guard let trippedAt else { return .reenable }
        return now - trippedAt >= cooldown ? reopen() : .suppress
    }

    private mutating func reopen() -> Action {
        trippedAt = nil
        timeouts.removeAll()
        return .reenable
    }
}
