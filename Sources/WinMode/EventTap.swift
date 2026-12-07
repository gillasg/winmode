import AppKit
import CoreGraphics

/// A single session-wide CGEventTap shared by all modules. Each handler may consume
/// an event by returning `true`.
final class EventTap {
    static let shared = EventTap()

    typealias Handler = (CGEventType, CGEvent) -> Bool
    private var handlers: [(id: ObjectIdentifier, handler: Handler)] = []
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    func add(_ owner: AnyObject, _ handler: @escaping Handler) {
        remove(owner)
        handlers.append((ObjectIdentifier(owner), handler))
    }

    func remove(_ owner: AnyObject) {
        handlers.removeAll { $0.id == ObjectIdentifier(owner) }
    }

    func startIfNeeded() {
        guard tap == nil else { return }
        let types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged,
                                    .mouseMoved, .keyDown, .keyUp, .flagsChanged]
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
    }

    fileprivate func dispatch(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port = tap { CGEvent.tapEnable(tap: port, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        for entry in handlers where entry.handler(type, event) {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }
}

private func eventTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    return Unmanaged<EventTap>.fromOpaque(refcon).takeUnretainedValue().dispatch(type, event)
}
