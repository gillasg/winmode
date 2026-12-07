import CoreGraphics

/// A window candidate for the Option+Tab switcher.
public struct SwitcherCandidate: Equatable, Sendable {
    public var windowID: UInt32
    public var pid: Int32
    public var bundleID: String?
    public var title: String
    /// Position in the global front-to-back stack; nil when off-screen (minimized / hidden).
    public var zIndex: Int?
    public var layer: Int
    public var size: CGSize
    public var isMinimized: Bool

    public init(windowID: UInt32, pid: Int32, bundleID: String?, title: String,
                zIndex: Int?, layer: Int = 0, size: CGSize, isMinimized: Bool = false) {
        self.windowID = windowID
        self.pid = pid
        self.bundleID = bundleID
        self.title = title
        self.zIndex = zIndex
        self.layer = layer
        self.size = size
        self.isMinimized = isMinimized
    }
}

public enum WindowSwitcherOrdering {
    public static let minimumSide: CGFloat = 40

    /// Keeps real, normal-layer windows and orders them most-recent first:
    /// visible windows by z-order, then hidden/minimized windows, each group stable.
    public static func order(_ candidates: [SwitcherCandidate],
                             excludingPID: Int32? = nil,
                             excludedBundleIDs: Set<String> = []) -> [SwitcherCandidate] {
        var seen = Set<UInt32>()
        let filtered = candidates.enumerated().filter { _, c in
            c.layer == 0 &&
            c.size.width >= minimumSide && c.size.height >= minimumSide &&
            c.pid != excludingPID &&
            !(c.bundleID.map(excludedBundleIDs.contains) ?? false) &&
            seen.insert(c.windowID).inserted
        }
        return filtered.sorted { a, b in
            let (ia, ca) = a, (ib, cb) = b
            switch (ca.zIndex, cb.zIndex) {
            case let (za?, zb?): return za == zb ? ia < ib : za < zb
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return ia < ib
            }
        }.map(\.element)
    }

    /// Index selected when the switcher opens: the second window (the "previous" one),
    /// like Windows Alt+Tab.
    public static func initialSelection(count: Int) -> Int {
        count > 1 ? 1 : 0
    }

    /// Wraps selection movement in either direction.
    public static func move(_ index: Int, by step: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index + step) % count + count) % count
    }
}
