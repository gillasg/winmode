import Testing
@testable import WinModeCore

@Suite struct EventTapGuardTests {
    @Test func isolatedTimeoutReenablesTap() {
        var guardState = EventTapGuard()
        #expect(guardState.recordTimeout(at: 100) == .reenable)
        #expect(!guardState.isTripped)
    }

    @Test func thirdTimeoutInsideWindowTripsBreaker() {
        var guardState = EventTapGuard()
        #expect(guardState.recordTimeout(at: 100) == .reenable)
        #expect(guardState.recordTimeout(at: 102) == .reenable)
        #expect(guardState.recordTimeout(at: 104) == .suppress)
        #expect(guardState.isTripped)
    }

    @Test func timeoutsSpreadBeyondWindowNeverTrip() {
        var guardState = EventTapGuard()
        for t in stride(from: 0.0, through: 60.0, by: 11.0) {
            #expect(guardState.recordTimeout(at: t) == .reenable)
        }
        #expect(!guardState.isTripped)
    }

    @Test func breakerHoldsTapShutThroughCooldown() {
        var guardState = EventTapGuard()
        _ = guardState.recordTimeout(at: 0)
        _ = guardState.recordTimeout(at: 1)
        #expect(guardState.recordTimeout(at: 2) == .suppress)
        #expect(guardState.retry(at: 5) == .suppress)
        #expect(guardState.isTripped)
        #expect(guardState.recordTimeout(at: 8) == .suppress)
        #expect(guardState.isTripped)
    }

    @Test func retryReopensAfterQuietWindow() {
        var guardState = EventTapGuard()
        _ = guardState.recordTimeout(at: 0)
        _ = guardState.recordTimeout(at: 1)
        _ = guardState.recordTimeout(at: 2)
        #expect(guardState.recordTimeout(at: 11) == .suppress)
        #expect(guardState.retry(at: 12) == .reenable)
        #expect(!guardState.isTripped)
    }

    @Test func reopeningClearsTimeoutHistory() {
        var guardState = EventTapGuard()
        _ = guardState.recordTimeout(at: 0)
        _ = guardState.recordTimeout(at: 1)
        _ = guardState.recordTimeout(at: 2)
        #expect(guardState.retry(at: 12) == .reenable)
        #expect(guardState.recordTimeout(at: 13) == .reenable)
        #expect(guardState.recordTimeout(at: 14) == .reenable)
        #expect(guardState.recordTimeout(at: 15) == .suppress)
    }

    @Test func retryWithoutTripAllowsTap() {
        var guardState = EventTapGuard()
        #expect(guardState.retry(at: 100) == .reenable)
        #expect(!guardState.isTripped)
    }

    @Test func oldTimeoutsFallOutOfTheWindow() {
        var guardState = EventTapGuard()
        _ = guardState.recordTimeout(at: 0)
        _ = guardState.recordTimeout(at: 1)
        // The first two are older than the rolling window, so this is a fresh run of
        // three timeouts, not a trip on the first two.
        #expect(guardState.recordTimeout(at: 21) == .reenable)
        #expect(guardState.recordTimeout(at: 22) == .reenable)
        #expect(guardState.recordTimeout(at: 23) == .suppress)
    }
}
