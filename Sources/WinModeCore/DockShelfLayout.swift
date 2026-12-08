import CoreGraphics

/// Sizes and spacing of the Dock hover shelf. Kept in one place so the SwiftUI view and
/// the panel placement always agree.
public struct DockShelfMetrics: Equatable, Sendable {
    public var preferredCardWidth: CGFloat = 220
    public var minimumCardWidth: CGFloat = 120
    /// The panel is never narrower than this, so the header (traffic lights, icon, name,
    /// window count) always fits. Cards stay centred inside the extra width.
    public var minimumPanelWidth: CGFloat = 264
    /// Card height as a fraction of card width.
    public var cardAspect: CGFloat = 0.627
    public var cardSpacing: CGFloat = 10
    public var padding: CGFloat = 12
    public var headerHeight: CGFloat = 22
    public var headerSpacing: CGFloat = 8
    public var titleHeight: CGFloat = 16
    public var titleSpacing: CGFloat = 4
    /// Distance kept between the shelf, the Dock icon and the screen edges.
    public var gap: CGFloat = 10
    public var maximumCards: Int = 8

    public init() {}
}

/// Resolved geometry for one presentation of the shelf, in Cocoa (bottom-left) space.
public struct DockShelfGeometry: Equatable, Sendable {
    public var size: CGSize
    public var origin: CGPoint
    public var cardWidth: CGFloat
    public var cardHeight: CGFloat
    /// How many of the app's windows fit. Extra windows are dropped, never clipped.
    public var visibleWindowCount: Int
    public var clampedHorizontally: Bool

    public init(size: CGSize, origin: CGPoint, cardWidth: CGFloat, cardHeight: CGFloat,
                visibleWindowCount: Int, clampedHorizontally: Bool) {
        self.size = size
        self.origin = origin
        self.cardWidth = cardWidth
        self.cardHeight = cardHeight
        self.visibleWindowCount = visibleWindowCount
        self.clampedHorizontally = clampedHorizontally
    }
}

/// Where the Dock lives relative to the screen.
public enum DockEdge: Equatable, Sendable {
    case bottom, left, right, top
}

/// Pure layout for the multi-window hover shelf.
///
/// The strip is centred on the hovered Dock icon, shrinks its cards when the app has many
/// windows, and is clamped so it never leaves the visible screen area.
public enum DockShelfLayout {
    /// Card size and visible count for `windowCount`, given the usable width.
    public static func content(windowCount: Int, availableWidth: CGFloat,
                               metrics: DockShelfMetrics = DockShelfMetrics()) -> (count: Int, cardWidth: CGFloat) {
        let wanted = max(1, windowCount)
        let usable = max(availableWidth, metrics.minimumCardWidth + metrics.padding * 2)
        let maxCount = max(1, min(wanted, metrics.maximumCards))

        func width(for count: Int, card: CGFloat) -> CGFloat {
            metrics.padding * 2 + CGFloat(count) * card + CGFloat(max(count - 1, 0)) * metrics.cardSpacing
        }

        // Keep the preferred card size while it fits, shrink it down to the minimum, and
        // only then drop the oldest windows from the strip.
        var count = maxCount
        var card = metrics.preferredCardWidth
        while true {
            let fit = (usable - metrics.padding * 2 - CGFloat(max(count - 1, 0)) * metrics.cardSpacing)
                / CGFloat(count)
            if fit >= metrics.preferredCardWidth { card = metrics.preferredCardWidth; break }
            if fit >= metrics.minimumCardWidth { card = fit; break }
            if count == 1 {
                card = max(min(metrics.minimumCardWidth, metrics.preferredCardWidth), fit)
                break
            }
            count -= 1
        }
        card = (card * 2).rounded(.down) / 2
        return (count, card)
    }

    public static func size(windowCount: Int, availableWidth: CGFloat,
                            metrics: DockShelfMetrics = DockShelfMetrics()) -> CGSize {
        let (count, card) = content(windowCount: windowCount, availableWidth: availableWidth, metrics: metrics)
        let height = metrics.padding * 2 + metrics.headerHeight + metrics.headerSpacing
            + card * metrics.cardAspect + metrics.titleSpacing + metrics.titleHeight
        let strip = metrics.padding * 2 + CGFloat(count) * card
            + CGFloat(max(count - 1, 0)) * metrics.cardSpacing
        let width = max(strip, min(metrics.minimumPanelWidth, availableWidth))
        return CGSize(width: min(width, availableWidth), height: height)
    }

    public static func edge(for anchor: CGRect, in visibleFrame: CGRect) -> DockEdge {
        if anchor.minX >= visibleFrame.maxX - 4 { return .right }
        if anchor.maxX <= visibleFrame.minX + 4 { return .left }
        if anchor.minY >= visibleFrame.maxY - 4 { return .top }
        return .bottom
    }

    /// Full placement for a shelf over `anchor` (the Dock icon's rect, Cocoa space).
    /// `screen` is the full screen frame, `visibleFrame` excludes the menu bar and Dock.
    public static func geometry(windowCount: Int, in visibleFrame: CGRect,
                                anchor: CGRect, screen: CGRect,
                                metrics: DockShelfMetrics = DockShelfMetrics()) -> DockShelfGeometry {
        let available = max(visibleFrame.width - metrics.gap * 2, metrics.minimumCardWidth + metrics.padding * 2)
        let size = size(windowCount: windowCount, availableWidth: available, metrics: metrics)
        let (count, card) = content(windowCount: windowCount, availableWidth: available, metrics: metrics)
        let cardHeight = card * metrics.cardAspect

        var x: CGFloat
        var y: CGFloat
        switch edge(for: anchor, in: visibleFrame) {
        case .bottom:
            x = anchor.midX - size.width / 2
            y = anchor.maxY + metrics.gap
        case .left:
            x = anchor.maxX + metrics.gap
            y = anchor.midY - size.height / 2
        case .right:
            x = anchor.minX - size.width - metrics.gap
            y = anchor.midY - size.height / 2
        case .top:
            x = anchor.midX - size.width / 2
            y = anchor.minY - size.height - metrics.gap
        }

        let minX = visibleFrame.minX + metrics.gap
        let maxX = visibleFrame.maxX - size.width - metrics.gap
        let minY = screen.minY + metrics.gap
        let maxY = visibleFrame.maxY - size.height - metrics.gap

        let clampedX = maxX >= minX ? min(max(x, minX), maxX) : minX
        let clampedY = maxY >= minY ? min(max(y, minY), maxY) : minY
        return DockShelfGeometry(size: size, origin: CGPoint(x: clampedX, y: clampedY),
                                 cardWidth: card, cardHeight: cardHeight,
                                 visibleWindowCount: count,
                                 clampedHorizontally: abs(clampedX - x) > 0.5)
    }
}
