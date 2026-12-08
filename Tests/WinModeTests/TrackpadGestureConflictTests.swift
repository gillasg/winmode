import Testing
@testable import WinModeCore

@Suite struct TrackpadGestureConflictTests {
    @Test func offOnEveryTrackpadIsNoConflict() {
        #expect(!TrackpadGestureConflict.hasThreeFingerVerticalConflict([0, 0]))
    }

    @Test func missionControlOrExposeOnThreeFingersIsAConflict() {
        #expect(TrackpadGestureConflict.hasThreeFingerVerticalConflict([2, 0]))
        #expect(TrackpadGestureConflict.hasThreeFingerVerticalConflict([0, 3]))
    }

    @Test func missingPreferenceFallsBackToTheSystemDefault() {
        // A missing key means the macOS default, which assigns Mission Control.
        #expect(TrackpadGestureConflict.hasThreeFingerVerticalConflict([nil]))
        #expect(TrackpadGestureConflict.hasThreeFingerVerticalConflict([0, nil]))
    }
}
