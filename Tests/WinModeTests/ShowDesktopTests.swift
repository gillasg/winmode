import Testing
@testable import WinModeCore

@Suite struct ShowDesktopStateMachineTests {
    @Test func swipeDownHidesVisibleWindowsAndRecordsThem() {
        var sm = ShowDesktopStateMachine<Int>()
        #expect(sm.handle(.down, visibleWindows: [1, 2, 3]) == .hide([1, 2, 3]))
        #expect(sm.state == .desktopShown(hidden: [1, 2, 3]))
        #expect(sm.isDesktopShown)
    }

    @Test func swipeUpWhileShownRestoresExactlyRecordedSet() {
        var sm = ShowDesktopStateMachine<Int>()
        _ = sm.handle(.down, visibleWindows: [4, 5])
        // Visible list at swipe-up time is irrelevant: we restore what we hid.
        #expect(sm.handle(.up, visibleWindows: [9]) == .restore([4, 5]))
        #expect(sm.state == .normal)
    }

    @Test func swipeUpWhenWindowsVisiblePassesThroughToMissionControl() {
        var sm = ShowDesktopStateMachine<Int>()
        #expect(sm.handle(.up, visibleWindows: [1]) == .passThrough)
        #expect(sm.state == .normal)
    }

    @Test func secondSwipeDownIsIgnored() {
        var sm = ShowDesktopStateMachine<Int>()
        _ = sm.handle(.down, visibleWindows: [1])
        #expect(sm.handle(.down, visibleWindows: [2]) == .none)
        #expect(sm.state == .desktopShown(hidden: [1]))
    }

    @Test func swipeDownWithNothingVisibleDoesNothing() {
        var sm = ShowDesktopStateMachine<Int>()
        #expect(sm.handle(.down, visibleWindows: []) == .none)
        #expect(sm.state == .normal)
    }

    @Test func duplicatesAreCollapsedPreservingOrder() {
        var sm = ShowDesktopStateMachine<Int>()
        #expect(sm.handle(.down, visibleWindows: [3, 1, 3, 2, 1]) == .hide([3, 1, 2]))
    }

    @Test func resetDropsStaleSetAndUpPassesThrough() {
        var sm = ShowDesktopStateMachine<Int>()
        _ = sm.handle(.down, visibleWindows: [1])
        sm.reset()
        #expect(sm.handle(.up, visibleWindows: [1]) == .passThrough)
    }

    @Test func fullCycleCanRepeat() {
        var sm = ShowDesktopStateMachine<String>()
        for _ in 0..<3 {
            #expect(sm.handle(.down, visibleWindows: ["a"]) == .hide(["a"]))
            #expect(sm.handle(.up, visibleWindows: []) == .restore(["a"]))
        }
    }
}

@Suite struct SwipeRecognizerTests {
    @Test func recognisesUpAndDownOncePerGesture() {
        var r = ThreeFingerSwipeRecognizer(threshold: 0.1)
        #expect(r.feed(fingerCount: 3, averageY: 0.5) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.35) == .down)
        #expect(r.feed(fingerCount: 3, averageY: 0.1) == nil) // already fired
        _ = r.feed(fingerCount: 0, averageY: 0)
        #expect(r.feed(fingerCount: 3, averageY: 0.2) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.35) == .up)
    }

    @Test func ignoresOtherFingerCountsAndSmallMoves() {
        var r = ThreeFingerSwipeRecognizer(threshold: 0.1)
        #expect(r.feed(fingerCount: 2, averageY: 0.1) == nil)
        #expect(r.feed(fingerCount: 2, averageY: 0.9) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.5) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.55) == nil)
        #expect(r.feed(fingerCount: 4, averageY: 0.1) == nil)
    }
}
