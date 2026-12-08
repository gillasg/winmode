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

    @Test func holdingAfterFiringDoesNotFireTwice() {
        var r = ThreeFingerSwipeRecognizer(threshold: 0.1, cooldown: 0.1)
        #expect(r.feed(fingerCount: 3, averageY: 0.8, timestamp: 1.0) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.5, timestamp: 1.05) == .down)
        // Fingers still on the glass and far past the threshold.
        #expect(r.feed(fingerCount: 3, averageY: 0.2, timestamp: 2.0) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.1, timestamp: 3.0) == nil)
    }

    @Test func slowDragIsNotASwipe() {
        var r = ThreeFingerSwipeRecognizer(threshold: 0.1, maximumDuration: 0.9)
        #expect(r.feed(fingerCount: 3, averageY: 0.8, timestamp: 10.0) == nil)
        // Two seconds of gentle movement takes longer than a swipe may.
        #expect(r.feed(fingerCount: 3, averageY: 0.4, timestamp: 12.0) == nil)
        // Measuring restarts, so the next quick move does fire.
        #expect(r.feed(fingerCount: 3, averageY: 0.2, timestamp: 12.1) == .down)
    }

    @Test func cooldownBlocksAnImmediateSecondSwipe() {
        var r = ThreeFingerSwipeRecognizer(threshold: 0.1, cooldown: 0.4)
        #expect(r.feed(fingerCount: 3, averageY: 0.2, timestamp: 5.0) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.5, timestamp: 5.1) == .up)
        _ = r.feed(fingerCount: 0, averageY: 0, timestamp: 5.15)
        // Lifting and immediately swiping again inside the cooldown is ignored.
        #expect(r.feed(fingerCount: 3, averageY: 0.9, timestamp: 5.2) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.1, timestamp: 5.25) == nil)
        // After the cooldown a new gesture works normally.
        #expect(r.feed(fingerCount: 3, averageY: 0.9, timestamp: 6.0) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.1, timestamp: 6.05) == .down)
    }

    @Test func resetClearsState() {
        var r = ThreeFingerSwipeRecognizer(threshold: 0.1)
        _ = r.feed(fingerCount: 3, averageY: 0.5)
        r.reset()
        #expect(r.feed(fingerCount: 3, averageY: 0.2) == nil)
        #expect(r.feed(fingerCount: 3, averageY: 0.5) == .up)
    }
}

@Suite struct ShowDesktopHiddenKeyTests {
    @Test func hiddenKeysExposeTheRecordedSet() {
        var sm = ShowDesktopStateMachine<Int>()
        #expect(sm.hiddenKeys.isEmpty)
        _ = sm.handle(.down, visibleWindows: [7, 8])
        #expect(sm.hiddenKeys == [7, 8])
        _ = sm.handle(.up, visibleWindows: [])
        #expect(sm.hiddenKeys.isEmpty)
    }
}
