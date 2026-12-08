import AppKit
import WinModeCore

/// Green zoom button → fill the visible frame on the SAME desktop, keeping the Dock and
/// menu bar. Option+click keeps the native separate-Space fullscreen.
final class WindowMaximizeManager: FeatureModule {
    /// Shared so Aero Snap, the Dock popover and the button all restore consistently.
    static var tracker = MaximizeTracker<CGWindowID>()

    private(set) var isRunning = false
    private var swallowNextUp = false

    func start() {
        isRunning = true
        EventTap.shared.add(self) { [weak self] type, event in self?.handle(type, event) ?? false }
    }

    func stop() {
        isRunning = false
        EventTap.shared.remove(self)
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .leftMouseDown:
            if event.flags.contains(.maskAlternate) { return false } // native fullscreen
            // Window-server pre-filter: only the traffic-light corner of a real window can
            // ask Accessibility who was clicked, so content clicks never wait on AX.
            guard let hit = WindowStack.topmost(at: event.location),
                  WindowChromeGeometry.isPointInTrafficLightStrip(event.location, windowBounds: hit.bounds),
                  let el = AX.element(at: event.location),
                  AX.string(el, kAXSubroleAttribute) == (kAXFullScreenButtonSubrole as String) ||
                  AX.string(el, kAXSubroleAttribute) == (kAXZoomButtonSubrole as String),
                  let window = Windows.containing(el) else { return false }
            swallowNextUp = true
            DispatchQueue.main.async { Self.toggle(window) }
            return true
        case .leftMouseUp where swallowNextUp:
            swallowNextUp = false
            return true
        default:
            return false
        }
    }

    static func toggle(_ window: WindowRef) {
        guard let current = AX.frame(window.element),
              let screen = Screens.screen(forAX: current) else { return }
        let visible = Screens.axVisibleFrame(screen)
        let target = tracker.toggle(key: window.windowID, current: current, visible: visible)
        AX.setFrame(window.element, target)
    }

    static func apply(_ zone: SnapZone, to window: WindowRef, on screen: NSScreen) {
        guard let current = AX.frame(window.element) else { return }
        let target = SnapGeometry.frame(for: zone, in: Screens.axVisibleFrame(screen))
        tracker.remember(current, for: window.windowID)
        AX.setFrame(window.element, target)
    }

    /// Restores the pre-snap frame; returns false when there was nothing to restore.
    @discardableResult
    static func restore(_ window: WindowRef) -> Bool {
        guard let frame = tracker.restore(key: window.windowID) else { return false }
        AX.setFrame(window.element, frame)
        return true
    }
}
