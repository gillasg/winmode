import AppKit
import CoreGraphics
import WinModeCore

/// A single session-wide CGEventTap shared by all modules. Each handler may consume an
/// event by returning `true`.
///
/// The tap sits in front of the user's live input, so its callback must stay microscopic.
/// Only the event types the modules actually inspect are subscribed, and handlers run their
/// pure geometry checks before any Accessibility IPC.
final class EventTap {
    static let shared = EventTap()

    typealias Handler = (CGEventType, CGEvent) -> Bool
    private var handlers: [(id: ObjectIdentifier, handler: Handler)] = []
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var guardState = EventTapGuard()
    private var recoveryScheduled = false

    func add(_ owner: AnyObject, _ handler: @escaping Handler) {
        remove(owner)
        handlers.append((ObjectIdentifier(owner), handler))
    }

    func remove(_ owner: AnyObject) {
        handlers.removeAll { $0.id == ObjectIdentifier(owner) }
    }

    func startIfNeeded() {
        guard tap == nil else { return }
        // Only what the modules look at. `.mouseMoved`, `.keyUp` and `.flagsChanged` are
        // never subscribed: every extra typed event widens the window in which a slow tap
        // could stall the user's input.
        let types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .keyDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .defaultTap, eventsOfInterest: mask,
                                           callback: eventTapCallback, userInfo: refcon) else {
            NSLog("WinMode: event tap unavailable (Accessibility not granted?)")
            return
        }
        tap = port
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func stop() {
        if let port = tap { CGEvent.tapEnable(tap: port, enable: false) }
        if let src = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes) }
        tap = nil
        source = nil
        guardState = EventTapGuard()
        recoveryScheduled = false
    }

    fileprivate func dispatch(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout:
            switch guardState.recordTimeout(at: ProcessInfo.processInfo.systemUptime) {
            case .reenable:
                if let port = tap { CGEvent.tapEnable(tap: port, enable: true) }
            case .suppress:
                NSLog("WinMode: event tap timed out again; leaving it off for %.0f s so macOS input stays responsive",
                      guardState.cooldown)
                scheduleRecovery()
            }
            return Unmanaged.passUnretained(event)
        case .tapDisabledByUserInput:
            if let port = tap { CGEvent.tapEnable(tap: port, enable: true) }
            return Unmanaged.passUnretained(event)
        default:
            for entry in handlers where entry.handler(type, event) {
                return nil
            }
            return Unmanaged.passUnretained(event)
        }
    }

    /// Tries to bring the tap back once the breaker has had its quiet window. If it trips
    /// again straight away, recovery is rescheduled instead of hot-looping the tap.
    private func scheduleRecovery() {
        guard !recoveryScheduled else { return }
        recoveryScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + guardState.cooldown) { [weak self] in
            guard let self else { return }
            self.recoveryScheduled = false
            guard let port = self.tap else { return }
            switch self.guardState.retry(at: ProcessInfo.processInfo.systemUptime) {
            case .reenable:
                CGEvent.tapEnable(tap: port, enable: true)
                NSLog("WinMode: event tap re-enabled after cooldown")
            case .suppress:
                self.scheduleRecovery()
            }
        }
    }
}

private func eventTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    return Unmanaged<EventTap>.fromOpaque(refcon).takeUnretainedValue().dispatch(type, event)
}
