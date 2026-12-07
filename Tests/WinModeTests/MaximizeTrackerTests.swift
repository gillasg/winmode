import CoreGraphics
import Testing
@testable import WinModeCore

@Suite struct MaximizeTrackerTests {
    let visible = CGRect(x: 0, y: 25, width: 1440, height: 800)
    let original = CGRect(x: 100, y: 120, width: 800, height: 500)

    @Test func toggleMaximizesThenRestoresOriginalFrame() {
        var t = MaximizeTracker<Int>()
        #expect(t.toggle(key: 1, current: original, visible: visible) == visible)
        #expect(t.savedFrame(for: 1) == original)
        #expect(t.toggle(key: 1, current: visible, visible: visible) == original)
        #expect(t.savedFrame(for: 1) == nil)
    }

    @Test func framesAreTrackedPerWindow() {
        var t = MaximizeTracker<Int>()
        let other = CGRect(x: 5, y: 40, width: 300, height: 300)
        _ = t.toggle(key: 1, current: original, visible: visible)
        _ = t.toggle(key: 2, current: other, visible: visible)
        #expect(t.toggle(key: 2, current: visible, visible: visible) == other)
        #expect(t.toggle(key: 1, current: visible, visible: visible) == original)
    }

    @Test func nearlyMaximizedCountsAsMaximized() {
        var t = MaximizeTracker<Int>(tolerance: 4)
        _ = t.toggle(key: 1, current: original, visible: visible)
        let jittered = visible.offsetBy(dx: 2, dy: -1)
        #expect(t.toggle(key: 1, current: jittered, visible: visible) == original)
    }

    @Test func chainedSnapsKeepTheFirstFreeFrame() {
        var t = MaximizeTracker<Int>()
        t.remember(original, for: 7)
        t.remember(CGRect(x: 0, y: 25, width: 720, height: 800), for: 7) // snapped left
        let first = t.restore(key: 7)
        let second = t.restore(key: 7)
        #expect(first == original)
        #expect(second == nil)
    }

    @Test func maximizedWithoutHistoryShrinksInsteadOfNoOp() {
        var t = MaximizeTracker<Int>()
        let target = t.toggle(key: 3, current: visible, visible: visible)
        #expect(target != visible)
        #expect(visible.contains(target))
    }
}
