import CoreGraphics
import Testing
@testable import WinModeCore

@Suite struct DockGeometryTests {
    // Top-left-origin space, like Accessibility and CGEvent.
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    // 25 pt menu bar on top, 60 pt Dock at the bottom.
    let bottomDock = CGRect(x: 0, y: 25, width: 1440, height: 815)

    @Test func clicksNearTheBottomEdgeCountAsDock() {
        #expect(DockGeometry.isPointInDockArea(CGPoint(x: 700, y: 870), screenFrame: screen, visibleFrame: bottomDock))
        #expect(DockGeometry.isPointInDockArea(CGPoint(x: 700, y: 845), screenFrame: screen, visibleFrame: bottomDock))
    }

    @Test func clicksInContentAreRejected() {
        #expect(!DockGeometry.isPointInDockArea(CGPoint(x: 700, y: 500), screenFrame: screen, visibleFrame: bottomDock))
        #expect(!DockGeometry.isPointInDockArea(CGPoint(x: 20, y: 500), screenFrame: screen, visibleFrame: bottomDock))
    }

    @Test func menuBarIsNotDock() {
        #expect(!DockGeometry.isPointInDockArea(CGPoint(x: 700, y: 10), screenFrame: screen, visibleFrame: bottomDock))
    }

    @Test func leftDockEdgeIsDetected() {
        let visible = CGRect(x: 70, y: 25, width: 1370, height: 815)
        #expect(DockGeometry.isPointInDockArea(CGPoint(x: 30, y: 400), screenFrame: screen, visibleFrame: visible))
        #expect(!DockGeometry.isPointInDockArea(CGPoint(x: 120, y: 400), screenFrame: screen, visibleFrame: visible))
        #expect(!DockGeometry.isPointInDockArea(CGPoint(x: 30, y: 5), screenFrame: screen, visibleFrame: visible))
    }

    @Test func rightDockEdgeIsDetected() {
        let visible = CGRect(x: 0, y: 25, width: 1370, height: 815)
        #expect(DockGeometry.isPointInDockArea(CGPoint(x: 1410, y: 400), screenFrame: screen, visibleFrame: visible))
        #expect(!DockGeometry.isPointInDockArea(CGPoint(x: 1300, y: 400), screenFrame: screen, visibleFrame: visible))
    }

    @Test func hiddenDockLeavesNoDockArea() {
        let visible = CGRect(x: 0, y: 25, width: 1440, height: 875)
        #expect(!DockGeometry.isPointInDockArea(CGPoint(x: 700, y: 890), screenFrame: screen, visibleFrame: visible))
    }

    @Test func pointsOffScreenAreRejected() {
        #expect(!DockGeometry.isPointInDockArea(CGPoint(x: 3000, y: 500), screenFrame: screen, visibleFrame: bottomDock))
    }
}

@Suite struct WindowChromeGeometryTests {
    let window = CGRect(x: 100, y: 120, width: 800, height: 500)

    @Test func trafficLightCornerIsAccepted() {
        #expect(WindowChromeGeometry.isPointInTrafficLightStrip(CGPoint(x: 155, y: 135), windowBounds: window))
    }

    @Test func clicksFurtherIntoTheTitlebarAreRejected() {
        #expect(!WindowChromeGeometry.isPointInTrafficLightStrip(CGPoint(x: 260, y: 135), windowBounds: window))
        #expect(!WindowChromeGeometry.isPointInTrafficLightStrip(CGPoint(x: 155, y: 200), windowBounds: window))
    }

    @Test func contentClicksAreRejected() {
        #expect(!WindowChromeGeometry.isPointInTrafficLightStrip(CGPoint(x: 500, y: 400), windowBounds: window))
        #expect(!WindowChromeGeometry.isPointInTitlebar(CGPoint(x: 500, y: 400), windowBounds: window))
    }

    @Test func titlebarHitBoxCoversTheDragHandle() {
        #expect(WindowChromeGeometry.isPointInTitlebar(CGPoint(x: 500, y: 130), windowBounds: window))
        #expect(!WindowChromeGeometry.isPointInTitlebar(CGPoint(x: 500, y: 170), windowBounds: window))
    }

    @Test func tinyPanelsAreNotWindows() {
        let panel = CGRect(x: 10, y: 10, width: 80, height: 30)
        #expect(!WindowChromeGeometry.isPointInTrafficLightStrip(CGPoint(x: 20, y: 20), windowBounds: panel))
        #expect(!WindowChromeGeometry.isPointInTitlebar(CGPoint(x: 20, y: 20), windowBounds: panel))
    }

    @Test func trafficLightBoxMatchesTheSpec() {
        #expect(WindowChromeGeometry.trafficLightHitBox(windowBounds: window)
                == CGRect(x: 100, y: 120, width: 100, height: 40))
    }
}
