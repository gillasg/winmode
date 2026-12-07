import AppKit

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
            guard event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift]).isEmpty,
                  let app = Dock.app(at: event.location),
                  app == NSWorkspace.shared.frontmostApplication,
                  !app.isHidden,
                  Windows.of(pid: app.processIdentifier).contains(where: { !$0.isMinimized })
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
