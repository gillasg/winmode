import CoreGraphics
import Testing
@testable import WinModeCore

@Suite struct WindowCensusTests {
    func window(_ id: UInt32,
                size: CGSize = CGSize(width: 900, height: 640),
                layer: Int = 0,
                onscreen: Bool = true,
                alpha: Double = 1,
                minimized: Bool = false,
                title: String = "Window") -> WindowFacts {
        WindowFacts(windowID: id, layer: layer,
                    bounds: CGRect(origin: .zero, size: size),
                    isOnscreen: onscreen, alpha: alpha, isMinimized: minimized, title: title)
    }

    @Test func realOnScreenWindowCounts() {
        #expect(WindowCensus.isRealWindow(window(1)))
        #expect(WindowCensus.count([window(1), window(2)]) == 2)
    }

    @Test func zeroSizeHelperSurfacesDoNotCount() {
        // Chromium/Electron builds keep GPU and work-area surfaces that are 0x0 or 1x1.
        #expect(!WindowCensus.isRealWindow(window(1, size: .zero)))
        #expect(!WindowCensus.isRealWindow(window(2, size: CGSize(width: 1, height: 1))))
        #expect(WindowCensus.count([window(3), window(4, size: .zero)]) == 1)
    }

    @Test func hiddenOffScreenHelpersWithTitlesDoNotCount() {
        // The v1 bug: a parked off-screen window with a title kept the app alive forever.
        let helper = window(9, onscreen: false, title: "Spotify")
        #expect(!WindowCensus.isRealWindow(helper))
        #expect(WindowCensus.count([helper]) == 0)
    }

    @Test func transparentOverlaysDoNotCount() {
        #expect(!WindowCensus.isRealWindow(window(1, alpha: 0)))
        #expect(!WindowCensus.isRealWindow(window(2, alpha: 0.01)))
    }

    @Test func nonZeroLayersDoNotCount() {
        #expect(!WindowCensus.isRealWindow(window(1, layer: 3)))    // panels, tooltips
        #expect(!WindowCensus.isRealWindow(window(2, layer: 25)))   // status items
    }

    @Test func minimizedWindowKeepsTheAppAlive() {
        // Minimizing is not closing, so it must never trigger a quit.
        #expect(WindowCensus.isRealWindow(window(1, onscreen: false, minimized: true)))
        #expect(WindowCensus.count([window(1, onscreen: false, minimized: true)]) == 1)
    }

    @Test func appIsOnlyFinishedWhenBothViewsAgree() {
        #expect(WindowCensus.remainingWindows(accessibility: 0, onScreen: 0) == 0)
        #expect(WindowCensus.remainingWindows(accessibility: 2, onScreen: 0) == 2)
        #expect(WindowCensus.remainingWindows(accessibility: 0, onScreen: 1) == 1)
    }

    @Test func countsByOwnerSkipsHelpersAndOtherProcesses() {
        let facts = [window(1), window(2, size: .zero), window(3), window(4)]
        let owners: [Int32] = [10, 10, 20, 30]
        let counts = WindowCensus.countsByOwner(facts, owner: { owners[$0] })
        #expect(counts == [10: 1, 20: 1, 30: 1])
    }

    @Test func spotifyStyleLastWindowCloseQuits() {
        let rules = AutoQuitRules(userExclusions: [])
        // The visible window is gone; only hidden helper surfaces remain.
        let leftovers = [window(1, onscreen: false, title: "Spotify"),
                         window(2, size: .zero),
                         window(3, onscreen: false, alpha: 0)]
        let onScreen = WindowCensus.count(leftovers)
        let remaining = WindowCensus.remainingWindows(accessibility: 0, onScreen: onScreen)
        #expect(rules.shouldQuit(bundleID: "com.spotify.client", remainingWindows: remaining))
    }

    @Test func helperWindowsDoNotHideAnOpenMainWindow() {
        let rules = AutoQuitRules(userExclusions: [])
        let windows = [window(1, size: .zero, onscreen: false), window(2)]
        let remaining = WindowCensus.remainingWindows(accessibility: 1,
                                                      onScreen: WindowCensus.count(windows))
        #expect(!rules.shouldQuit(bundleID: "com.spotify.client", remainingWindows: remaining))
    }

    @Test func excludedAppsAreNotQuitEvenWhenWindowless() {
        let rules = AutoQuitRules(userExclusions: ["com.spotify.client"])
        #expect(!rules.shouldQuit(bundleID: "com.spotify.client", remainingWindows: 0))
        #expect(rules.shouldQuit(bundleID: "com.google.Chrome", remainingWindows: 0))
    }
}
