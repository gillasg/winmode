import AppKit
import Carbon.HIToolbox
import WinModeCore

/// Drag-to-edge snapping with a glass preview, plus Control+Option keyboard snapping.
///
/// Shortcuts (Control+Option +):
///   ← / →  halves      ↑  maximize (same desktop)      ↓  restore / minimize
///   U I J K  top-left, top-right, bottom-left, bottom-right quarters
final class AeroSnapManager: FeatureModule {
    private(set) var isRunning = false
    private let overlay = SnapOverlayWindow()

    private var dragWindow: WindowRef?
    private var dragStartFrame: CGRect?
    private var isMoving = false
    private var dragEvents = 0
    private var zone: SnapZone?
    private var zoneScreen: NSScreen?

    func start() {
        isRunning = true
        EventTap.shared.add(self) { [weak self] type, event in self?.handle(type, event) ?? false }
    }

    func stop() {
        isRunning = false
        EventTap.shared.remove(self)
        resetDrag()
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .leftMouseDown:
            resetDrag()
            guard AppSettings.shared[.aeroSnap] else { return false }
            if let el = AX.element(at: event.location), let w = Windows.containing(el) {
                dragWindow = w
                dragStartFrame = AX.frame(w.element)
            }
        case .leftMouseDragged:
            guard let window = dragWindow else { return false }
            dragEvents += 1
            if !isMoving {
                // Only a move (not a resize or a drag inside content) counts.
                guard dragEvents % 3 == 0, let start = dragStartFrame,
                      let now = AX.frame(window.element) else { return false }
                isMoving = now.origin != start.origin && now.size == start.size
                if !isMoving && dragEvents > 30 { dragWindow = nil }
                return false
            }
            updateZone(at: event.location)
        case .leftMouseUp:
            if isMoving, let zone, let screen = zoneScreen, let window = dragWindow {
                DispatchQueue.main.async {
                    WindowMaximizeManager.apply(zone, to: window, on: screen)
                }
            } else if isMoving, let window = dragWindow {
                // Dragging a snapped window away forgets its restore frame (like Windows).
                WindowMaximizeManager.tracker.forget(window.windowID)
            }
            resetDrag()
        case .keyDown:
            return handleShortcut(event)
        default:
            break
        }
        return false
    }

    private func updateZone(at point: CGPoint) {
        guard let screen = Screens.screen(atAX: point) else { overlay.hide(); zone = nil; return }
        let newZone = SnapGeometry.zone(at: point, in: Screens.axFrame(screen))
        guard newZone != zone || screen != zoneScreen else { return }
        zone = newZone
        zoneScreen = screen
        if let newZone {
            overlay.show(axFrame: SnapGeometry.frame(for: newZone, in: Screens.axVisibleFrame(screen)))
        } else {
            overlay.hide()
        }
    }

    private func resetDrag() {
        dragWindow = nil
        dragStartFrame = nil
        isMoving = false
        dragEvents = 0
        zone = nil
        zoneScreen = nil
        overlay.hide()
    }

    // MARK: Keyboard

    private func handleShortcut(_ event: CGEvent) -> Bool {
        guard AppSettings.shared[.keyboardSnap] else { return false }
        let flags = event.flags.intersection([.maskControl, .maskAlternate, .maskCommand, .maskShift])
        guard flags == [.maskControl, .maskAlternate] else { return false }
        let key = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let zone: SnapZone?
        switch key {
        case kVK_LeftArrow: zone = .leftHalf
        case kVK_RightArrow: zone = .rightHalf
        case kVK_UpArrow: zone = .maximize
        case kVK_ANSI_U: zone = .topLeft
        case kVK_ANSI_I: zone = .topRight
        case kVK_ANSI_J: zone = .bottomLeft
        case kVK_ANSI_K: zone = .bottomRight
        case kVK_DownArrow: zone = nil
        default: return false
        }
        DispatchQueue.main.async {
            guard let window = Windows.focused(), let frame = AX.frame(window.element),
                  let screen = Screens.screen(forAX: frame) else { return }
            if let zone {
                WindowMaximizeManager.apply(zone, to: window, on: screen)
            } else if !WindowMaximizeManager.restore(window) {
                window.minimize()
            }
        }
        return true
    }
}
