import Foundation

/// Detects whether macOS itself already uses three-finger vertical swipes.
///
/// The trackpad preference `TrackpadThreeFingerVertSwipeGesture` is `0` when the
/// gesture is off, `2` for Mission Control and `3` for App Exposé. A missing value
/// means the system default, which is Mission Control on three fingers.
public enum TrackpadGestureConflict {
    public static let verticalSwipePreference = "TrackpadThreeFingerVertSwipeGesture"

    /// True when any trackpad still has a three-finger vertical action assigned.
    /// Pass one value per trackpad: built-in, then each Bluetooth trackpad.
    public static func hasThreeFingerVerticalConflict(_ values: [Int?]) -> Bool {
        values.contains { ($0 ?? 2) != 0 }
    }
}
