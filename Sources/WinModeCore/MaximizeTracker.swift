import CoreGraphics

/// Remembers each window's frame before it was maximized or snapped, so a second
/// toggle puts it back exactly where it was.
public struct MaximizeTracker<Key: Hashable> {
    private var saved: [Key: CGRect] = [:]
    public var tolerance: CGFloat

    public init(tolerance: CGFloat = 4) {
        self.tolerance = tolerance
    }

    public func savedFrame(for key: Key) -> CGRect? { saved[key] }

    /// Records `frame` as the restore frame unless one is already stored, so chained
    /// snaps (left half, then maximize) still restore to the original free frame.
    public mutating func remember(_ frame: CGRect, for key: Key) {
        if saved[key] == nil { saved[key] = frame }
    }

    public mutating func forget(_ key: Key) { saved[key] = nil }

    public func isMaximized(_ current: CGRect, visible: CGRect) -> Bool {
        approximatelyEqual(current, visible)
    }

    /// Returns the frame to apply when the maximize button / shortcut is used.
    public mutating func toggle(key: Key, current: CGRect, visible: CGRect) -> CGRect {
        if isMaximized(current, visible: visible) {
            if let previous = saved.removeValue(forKey: key) { return previous }
            // Maximized by someone else and nothing to restore: shrink to a centred frame.
            return visible.insetBy(dx: visible.width * 0.1, dy: visible.height * 0.1).integral
        }
        remember(current, for: key)
        return visible
    }

    /// Frame to restore on "un-snap"; consumes the stored frame.
    public mutating func restore(key: Key) -> CGRect? {
        saved.removeValue(forKey: key)
    }

    private func approximatelyEqual(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance &&
        abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }
}
