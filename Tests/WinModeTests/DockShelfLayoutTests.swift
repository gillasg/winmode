import CoreGraphics
import Testing
@testable import WinModeCore

@Suite struct DockShelfLayoutTests {
    // A 14" display with the Dock at the bottom.
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let visible = CGRect(x: 0, y: 80, width: 1512, height: 902)
    let metrics = DockShelfMetrics()

    func icon(_ midX: CGFloat, y: CGFloat = 10) -> CGRect {
        CGRect(x: midX - 28, y: y, width: 56, height: 56)
    }

    @Test func singleWindowIsCentredOverTheIcon() {
        let anchor = icon(728)
        let g = DockShelfLayout.geometry(windowCount: 1, in: visible, anchor: anchor, screen: screen)
        #expect(abs(g.size.width / 2 + g.origin.x - anchor.midX) <= 0.5)
        #expect(g.origin.y >= anchor.maxY)
        #expect(!g.clampedHorizontally)
        #expect(g.visibleWindowCount == 1)
    }

    @Test func twoWindowsStayCentredOverTheIcon() {
        let anchor = icon(728)
        let g = DockShelfLayout.geometry(windowCount: 2, in: visible, anchor: anchor, screen: screen)
        #expect(abs(g.size.width / 2 + g.origin.x - anchor.midX) <= 0.5)
        #expect(!g.clampedHorizontally)
        #expect(g.visibleWindowCount == 2)
        #expect(g.cardWidth == metrics.preferredCardWidth)
    }

    @Test func stripIsClampedToTheLeftEdge() {
        let anchor = icon(28)
        let g = DockShelfLayout.geometry(windowCount: 2, in: visible, anchor: anchor, screen: screen)
        #expect(g.origin.x == visible.minX + metrics.gap)
        #expect(g.clampedHorizontally)
        #expect(g.origin.x >= visible.minX)
    }

    @Test func stripIsClampedToTheRightEdge() {
        let anchor = icon(1484)
        let g = DockShelfLayout.geometry(windowCount: 3, in: visible, anchor: anchor, screen: screen)
        #expect(abs(g.origin.x + g.size.width - (visible.maxX - metrics.gap)) <= 0.5)
        #expect(g.clampedHorizontally)
    }

    @Test func panelIsWideEnoughForTheHeader() {
        let g = DockShelfLayout.geometry(windowCount: 1, in: visible, anchor: icon(728), screen: screen)
        #expect(g.size.width >= metrics.minimumPanelWidth)
        #expect(abs(g.size.width / 2 + g.origin.x - 728) <= 0.5)
    }

    @Test func manyWindowsShrinkCardsInsteadOfOverflowing() {
        let g = DockShelfLayout.geometry(windowCount: 40, in: visible, anchor: icon(728), screen: screen)
        #expect(g.visibleWindowCount == metrics.maximumCards)
        #expect(g.cardWidth >= metrics.minimumCardWidth)
        #expect(g.cardWidth <= metrics.preferredCardWidth)
        let strip = metrics.padding * 2 + CGFloat(g.visibleWindowCount) * g.cardWidth
            + CGFloat(g.visibleWindowCount - 1) * metrics.cardSpacing
        #expect(strip <= visible.width - metrics.gap * 2 + 0.01)
        #expect(g.size.width <= visible.width - metrics.gap * 2 + 0.01)
    }

    @Test func cardHeightFollowsCardWidth() {
        let g = DockShelfLayout.geometry(windowCount: 2, in: visible, anchor: icon(728), screen: screen)
        #expect(abs(g.cardHeight - g.cardWidth * metrics.cardAspect) <= 0.01)
        #expect(g.size.height > g.cardHeight)
    }

    @Test func shelfSitsAboveABottomDock() {
        let anchor = icon(728)
        let g = DockShelfLayout.geometry(windowCount: 2, in: visible, anchor: anchor, screen: screen)
        #expect(g.origin.y >= anchor.maxY)
        #expect(g.origin.y + g.size.height <= visible.maxY)
    }

    @Test func leftDockPlacesTheShelfBesideTheIcon() {
        let leftVisible = CGRect(x: 80, y: 0, width: 1432, height: 982)
        let anchor = CGRect(x: 10, y: 400, width: 56, height: 56)
        let g = DockShelfLayout.geometry(windowCount: 1, in: leftVisible,
                                         anchor: anchor, screen: screen)
        #expect(g.origin.x == leftVisible.minX + metrics.gap)
        #expect(g.origin.x >= anchor.maxX)
        #expect(abs(g.origin.y + g.size.height / 2 - anchor.midY) <= 0.5)
    }

    @Test func rightDockPlacesTheShelfBesideTheIcon() {
        let rightVisible = CGRect(x: 0, y: 0, width: 1432, height: 982)
        let anchor = CGRect(x: 1448, y: 400, width: 56, height: 56)
        let g = DockShelfLayout.geometry(windowCount: 1, in: rightVisible,
                                         anchor: anchor, screen: screen)
        #expect(abs(g.origin.x + g.size.width - (rightVisible.maxX - metrics.gap)) <= 0.5)
        #expect(g.origin.x + g.size.width <= anchor.minX)
    }

    @Test func narrowScreenStillFitsOneCard() {
        let narrow = CGRect(x: 0, y: 80, width: 300, height: 600)
        let g = DockShelfLayout.geometry(windowCount: 5, in: narrow, anchor: icon(150), screen: screen)
        #expect(g.size.width <= narrow.width)
        #expect(g.visibleWindowCount >= 1)
        #expect(g.cardWidth >= metrics.minimumCardWidth || g.visibleWindowCount == 1)
        #expect(g.origin.x >= narrow.minX)
    }

    @Test func zeroWindowsStillProducesAUsablePanel() {
        let g = DockShelfLayout.geometry(windowCount: 0, in: visible, anchor: icon(728), screen: screen)
        #expect(g.visibleWindowCount == 1)
        #expect(g.size.width > 0 && g.size.height > 0)
    }
}
