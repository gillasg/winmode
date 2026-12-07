import CoreGraphics
import Testing
@testable import WinModeCore

@Suite struct WindowSwitcherOrderingTests {
    func c(_ id: UInt32, pid: Int32 = 1, z: Int?, layer: Int = 0,
           size: CGSize = CGSize(width: 800, height: 600), bundle: String? = "x") -> SwitcherCandidate {
        SwitcherCandidate(windowID: id, pid: pid, bundleID: bundle, title: "w\(id)",
                          zIndex: z, layer: layer, size: size, isMinimized: z == nil)
    }

    @Test func ordersByZThenOffscreenLast() {
        let out = WindowSwitcherOrdering.order([c(1, z: nil), c(2, z: 5), c(3, z: 0), c(4, z: nil), c(5, z: 2)])
        #expect(out.map(\.windowID) == [3, 5, 2, 1, 4])
    }

    @Test func filtersNonNormalTinyOwnAndExcluded() {
        let out = WindowSwitcherOrdering.order(
            [c(1, z: 0, layer: 25),
             c(2, z: 1, size: CGSize(width: 10, height: 600)),
             c(3, pid: 99, z: 2),
             c(4, z: 3, bundle: "com.apple.dock"),
             c(5, z: 4),
             c(5, z: 6)],
            excludingPID: 99, excludedBundleIDs: ["com.apple.dock"])
        #expect(out.map(\.windowID) == [5])
    }

    @Test func individualWindowsOfSameAppAreKeptSeparate() {
        let out = WindowSwitcherOrdering.order([c(10, pid: 7, z: 1), c(11, pid: 7, z: 0)])
        #expect(out.map(\.windowID) == [11, 10])
    }

    @Test func selectionStartsOnPreviousWindowAndWraps() {
        #expect(WindowSwitcherOrdering.initialSelection(count: 0) == 0)
        #expect(WindowSwitcherOrdering.initialSelection(count: 1) == 0)
        #expect(WindowSwitcherOrdering.initialSelection(count: 4) == 1)
        #expect(WindowSwitcherOrdering.move(3, by: 1, count: 4) == 0)
        #expect(WindowSwitcherOrdering.move(0, by: -1, count: 4) == 3)
        #expect(WindowSwitcherOrdering.move(0, by: 1, count: 0) == 0)
    }
}
