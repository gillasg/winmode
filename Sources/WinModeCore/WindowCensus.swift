import CoreGraphics

/// What a window looks like to the window server, independent of any API framework.
/// Both the Accessibility element list and the CoreGraphics window list are mapped
/// into this shape before a decision is made.
public struct WindowFacts: Equatable, Sendable {
    public var windowID: UInt32
    public var layer: Int
    public var bounds: CGRect
    public var isOnscreen: Bool
    public var alpha: Double
    public var isMinimized: Bool
    /// Informational only. A title never makes a window real: Electron apps give their
    /// hidden helper windows titles too.
    public var title: String

    public init(windowID: UInt32, layer: Int, bounds: CGRect,
                isOnscreen: Bool, alpha: Double = 1, isMinimized: Bool = false,
                title: String = "") {
        self.windowID = windowID
        self.layer = layer
        self.bounds = bounds
        self.isOnscreen = isOnscreen
        self.alpha = alpha
        self.isMinimized = isMinimized
        self.title = title
    }
}

/// Decides which windows are "real" for the purpose of Auto-Quit.
///
/// Apps such as Spotify, Slack, VS Code and Chrome are Electron/Chromium builds. Besides
/// their real window they keep extra windows around: zero-byte GPU surfaces, hidden
/// off-screen work areas and transparent helper windows, most of which still carry a
/// title. Those must not keep an app alive after its last visible window closed.
public enum WindowCensus {
    /// Anything smaller than this on either side is an implementation detail, not a window.
    public static let minimumSide: CGFloat = 40

    /// A window that should count as "the app is still in use".
    public static func isRealWindow(_ window: WindowFacts) -> Bool {
        guard window.layer == 0 else { return false }
        guard window.bounds.width >= minimumSide, window.bounds.height >= minimumSide else { return false }
        guard window.alpha > 0.05 else { return false }
        // Off-screen windows only count when they are genuinely minimized; a hidden
        // helper window parked outside the display does not.
        return window.isOnscreen || window.isMinimized
    }

    public static func count(_ windows: [WindowFacts]) -> Int {
        windows.reduce(0) { $0 + (isRealWindow($1) ? 1 : 0) }
    }

    /// Real windows per owning process, in one pass.
    public static func countsByOwner(_ windows: [WindowFacts], owner: (Int) -> Int32) -> [Int32: Int] {
        var counts: [Int32: Int] = [:]
        for (index, window) in windows.enumerated() where isRealWindow(window) {
            counts[owner(index), default: 0] += 1
        }
        return counts
    }

    /// Accessibility sees windows on every Space, including minimized ones. CoreGraphics
    /// sees what is physically on screen right now. An app is finished only when both
    /// views agree there is nothing left.
    public static func remainingWindows(accessibility: Int, onScreen: Int) -> Int {
        max(accessibility, onScreen)
    }
}
