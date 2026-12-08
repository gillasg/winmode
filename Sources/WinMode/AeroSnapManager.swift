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

    /// Every Accessibility request made for a drag runs here, off the event-tap callback,
    /// so a busy app can never hold up the user's mouse.
    private let axQueue = DispatchQueue(label: "com.gillasg.winmode.aerosnap.ax", qos: .userInteractive)

    private var dragSession: UInt64 = 0
    private var dragWindow: WindowRef?
    private var dragStartFrame: CGRect?
    private var isMoving = false
    private var dragEvents = 0
    private var frameSamplePending = false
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
            // Window server only: the click must land in a window's titlebar before we
            // spend a single Accessibility message, and even that happens off-thread.
            guard let hit = WindowStack.topmost(at: event.location),
                  WindowChromeGeometry.isPointInTitlebar(event.location, windowBounds: hit.bounds)
            else { return false }
            lookUpDragWindow(at: event.location)
        case .leftMouseDragged:
            guard dragWindow != nil else { return false }
            dragEvents += 1
            if isMoving {
                updateZone(at: event.location)
            } else {
                sampleDragFrame()
            }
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

    /// Resolves the window under the initial click on the AX queue and hands the result
    /// back to the main thread. If the click was already released, `dragSession` has moved
    /// on and the stale result is dropped.
    private func lookUpDragWindow(at point: CGPoint) {
        let session = dragSession
        axQueue.async { [weak self] in
            guard let self else { return }
            guard let el = AX.element(at: point),
                  let window = Windows.containing(el) else { return }
            let startFrame = AX.frame(window.element)
            DispatchQueue.main.async {
                guard self.dragSession == session else { return }
                self.dragWindow = window
                self.dragStartFrame = startFrame
            }
        }
    }

    /// Samples the window frame on the AX queue to tell a titlebar move from a drag inside
    /// the window's content. At most one sample is in flight at a time.
    private func sampleDragFrame() {
        guard !frameSamplePending, dragEvents % 3 == 0,
              let start = dragStartFrame, let window = dragWindow else { return }
        frameSamplePending = true
        let session = dragSession
        axQueue.async { [weak self] in
            let now = AX.frame(window.element)
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.dragSession == session else { return }
                self.frameSamplePending = false
                self.isMoving = now.map {
                    $0.origin != start.origin && $0.size == start.size
                } ?? false
                if !self.isMoving && self.dragEvents > 30 { self.dragWindow = nil }
            }
        }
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
        dragSession &+= 1
        dragWindow = nil
        dragStartFrame = nil
        isMoving = false
        dragEvents = 0
        frameSamplePending = false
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
