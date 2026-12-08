import CoreGraphics

/// Pure, cheap hit tests that run before any Accessibility IPC. A click that fails these
/// costs a couple of frame checks, so ordinary clicks never reach the Accessibility API.
public enum DockGeometry {
    /// Whether a point falls on a screen edge occupied by the Dock. The edges are derived
    /// from `NSScreen.frame` versus `NSScreen.visibleFrame`, so the two rects and `point`
    /// must share one coordinate space. The app uses top-left-origin Accessibility space,
    /// where the Dock at the bottom leaves a gap at the largest `y`.
    ///
    /// A hidden (auto-hiding) Dock leaves no gap, so it reports no Dock area and the event
    /// tap stays out of the way instead of paying for a pointless Accessibility round trip.
    public static func isPointInDockArea(_ point: CGPoint,
                                         screenFrame: CGRect,
                                         visibleFrame: CGRect,
                                         margin: CGFloat = 8) -> Bool {
        guard screenFrame.insetBy(dx: -margin, dy: -margin).contains(point) else { return false }

        let bottomGap = screenFrame.maxY - visibleFrame.maxY
        if bottomGap > 1, point.y >= visibleFrame.maxY - margin {
            return true
        }

        let leftGap = visibleFrame.minX - screenFrame.minX
        if leftGap > 1, point.x <= visibleFrame.minX + margin,
           point.y >= visibleFrame.minY - margin {
            return true
        }

        let rightGap = screenFrame.maxX - visibleFrame.maxX
        if rightGap > 1, point.x >= visibleFrame.maxX - margin,
           point.y >= visibleFrame.minY - margin {
            return true
        }

        return false
    }
}

/// Window-chrome hit boxes in top-left-origin (Accessibility / CGWindowList) coordinates.
public enum WindowChromeGeometry {
    /// Width of the traffic-light strip at the top-left of a window.
    public static let trafficLightWidth: CGFloat = 100
    /// Height of that strip: standard title bars and unified toolbars both fit.
    public static let titlebarHeight: CGFloat = 40
    /// Smallest window worth asking Accessibility about.
    public static let minimumWindowWidth: CGFloat = 120
    public static let minimumWindowHeight: CGFloat = 60

    /// Whether a rect is big enough to be a standard window rather than a panel or tooltip.
    public static func isPlausibleWindow(_ bounds: CGRect) -> Bool {
        bounds.width >= minimumWindowWidth && bounds.height >= minimumWindowHeight
    }

    /// Where the close/minimise/zoom buttons can be.
    public static func trafficLightHitBox(windowBounds: CGRect) -> CGRect {
        CGRect(x: windowBounds.minX,
               y: windowBounds.minY,
               width: min(trafficLightWidth, windowBounds.width),
               height: min(titlebarHeight, windowBounds.height))
    }

    /// True when `point` falls where the traffic lights live. Used to skip `.element(at:)`
    /// for every click in page content, an editor or a game.
    public static func isPointInTrafficLightStrip(_ point: CGPoint, windowBounds: CGRect) -> Bool {
        isPlausibleWindow(windowBounds)
            && trafficLightHitBox(windowBounds: windowBounds).contains(point)
    }

    /// True when `point` falls in a window's titlebar, the only place a titlebar drag that
    /// can be snapped starts.
    public static func isPointInTitlebar(_ point: CGPoint, windowBounds: CGRect) -> Bool {
        guard isPlausibleWindow(windowBounds) else { return false }
        return point.x >= windowBounds.minX && point.x <= windowBounds.maxX
            && point.y >= windowBounds.minY && point.y <= windowBounds.minY + titlebarHeight
    }
}
