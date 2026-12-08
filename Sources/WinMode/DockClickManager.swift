import AppKit
import WinModeCore

/// Clicking the Dock icon of the app that is already frontmost hides it
/// (Windows taskbar behaviour). Clicking again restores it via the normal Dock path.
final class DockClickManager: FeatureModule {
    private(set) var isRunning = false
    private var swallowNextUp = false

    func start() {
        isRunning = true
        EventTap.shared.add(self) { [weak self] type, event in
            self?.handle(type, event) ?? false
        }
    }

    func stop() {
        isRunning = false
        EventTap.shared.remove(self)
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .leftMouseDown:
            guard event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift]).isEmpty
            else { return false }
            // Pure screen-edge geometry first: a click anywhere else costs no Accessibility
            // round trip, so page content, editors and games stay untouched.
            guard Dock.isPointInDockArea(event.location) else { return false }
            guard let app = Dock.app(at: event.location),
                  app == NSWorkspace.shared.frontmostApplication,
                  !app.isHidden,
                  WindowCensus.count(Windows.onScreenFacts(pid: app.processIdentifier)) > 0
            else { return false }
            swallowNextUp = true
            app.hide()
            return true
        case .leftMouseUp where swallowNextUp:
            swallowNextUp = false
            return true
        default:
            return false
        }
    }
}
