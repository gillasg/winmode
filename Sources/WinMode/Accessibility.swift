import AppKit
import ApplicationServices
import WinModeCore

/// Maps an Accessibility window element to its CoreGraphics window number.
/// Widely used, stable private symbol in HIServices; there is no public equivalent.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Thin, typed wrapper over the C Accessibility API.
enum AX {
    static let systemWide = AXUIElementCreateSystemWide()

    static func value(_ el: AXUIElement, _ attr: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success ? v : nil
    }

    static func string(_ el: AXUIElement, _ attr: String) -> String? {
        value(el, attr) as? String
    }

    static func bool(_ el: AXUIElement, _ attr: String) -> Bool? {
        (value(el, attr) as? NSNumber)?.boolValue
    }

    static func element(_ el: AXUIElement, _ attr: String) -> AXUIElement? {
        guard let v = value(el, attr), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    static func elements(_ el: AXUIElement, _ attr: String) -> [AXUIElement] {
        (value(el, attr) as? [AXUIElement]) ?? []
    }

    @discardableResult
    static func set(_ el: AXUIElement, _ attr: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(el, attr as CFString, value) == .success
    }

    @discardableResult
    static func perform(_ el: AXUIElement, _ action: String) -> Bool {
        AXUIElementPerformAction(el, action as CFString) == .success
    }

    static func pid(_ el: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(el, &pid) == .success ? pid : nil
    }

    static func windowID(_ el: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        return _AXUIElementGetWindow(el, &id) == .success && id != 0 ? id : nil
    }

    /// Element under a top-left-origin global point.
    static func element(at point: CGPoint) -> AXUIElement? {
        var el: AXUIElement?
        let r = AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &el)
        return r == .success ? el : nil
    }

    // MARK: Geometry (top-left origin)

    static func frame(_ el: AXUIElement) -> CGRect? {
        guard let p = value(el, kAXPositionAttribute), let s = value(el, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &origin)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        return CGRect(origin: origin, size: size)
    }

    static func setFrame(_ el: AXUIElement, _ rect: CGRect) {
        var origin = rect.origin, size = rect.size
        // Size, position, size: lets the window cross displays and clamp correctly.
        if let s = AXValueCreate(.cgSize, &size) { set(el, kAXSizeAttribute, s) }
        if let p = AXValueCreate(.cgPoint, &origin) { set(el, kAXPositionAttribute, p) }
        if let s = AXValueCreate(.cgSize, &size) { set(el, kAXSizeAttribute, s) }
    }
}

/// A single top-level window of some application.
struct WindowRef: Identifiable, Hashable {
    let element: AXUIElement
    let pid: pid_t
    let windowID: CGWindowID
    var title: String
    var isMinimized: Bool

    var id: CGWindowID { windowID }
    var app: NSRunningApplication? { NSRunningApplication(processIdentifier: pid) }

    static func == (a: WindowRef, b: WindowRef) -> Bool { a.windowID == b.windowID }
    func hash(into h: inout Hasher) { h.combine(windowID) }

    // MARK: Actions

    func raise() {
        if isMinimized { AX.set(element, kAXMinimizedAttribute, kCFBooleanFalse) }
        app?.unhide()
        app?.activate()
        AX.set(element, kAXMainAttribute, kCFBooleanTrue)
        AX.perform(element, kAXRaiseAction)
    }

    func minimize() { AX.set(element, kAXMinimizedAttribute, kCFBooleanTrue) }

    func close() {
        if let button = AX.element(element, kAXCloseButtonAttribute) {
            AX.perform(button, kAXPressAction)
        }
    }

    func toggleMaximize() { WindowMaximizeManager.toggle(self) }
}

enum Windows {
    /// Standard windows of an app (current Space, including minimized ones).
    static func of(pid: pid_t) -> [WindowRef] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        return AX.elements(app, kAXWindowsAttribute).compactMap { make($0, pid: pid) }
    }

    static func make(_ el: AXUIElement, pid: pid_t) -> WindowRef? {
        guard AX.string(el, kAXSubroleAttribute) == (kAXStandardWindowSubrole as String),
              let id = AX.windowID(el) else { return nil }
        return WindowRef(element: el, pid: pid, windowID: id,
                         title: AX.string(el, kAXTitleAttribute) ?? "",
                         isMinimized: AX.bool(el, kAXMinimizedAttribute) ?? false)
    }

    /// The window that owns an arbitrary UI element.
    static func containing(_ el: AXUIElement) -> WindowRef? {
        guard let pid = AX.pid(el) else { return nil }
        if AX.string(el, kAXRoleAttribute) == (kAXWindowRole as String) { return make(el, pid: pid) }
        guard let win = AX.element(el, kAXWindowAttribute) else { return nil }
        return make(win, pid: pid)
    }

    /// The frontmost app's focused window.
    static func focused() -> WindowRef? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AXUIElementCreateApplication(pid)
        guard let win = AX.element(app, kAXFocusedWindowAttribute) else { return nil }
        return make(win, pid: pid)
    }

    /// Normal-layer windows that are on screen right now, front to back (CoreGraphics view).
    static func onScreenInfo() -> [[String: Any]] {
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        return (CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]]) ?? []
    }

    /// Number of normal windows an app owns across all Spaces (CoreGraphics view).
    static func countAllSpaces(pid: pid_t) -> Int {
        let all = (CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID)
                   as? [[String: Any]]) ?? []
        return all.filter { info in
            (info[kCGWindowOwnerPID as String] as? pid_t) == pid &&
            (info[kCGWindowLayer as String] as? Int) == 0 &&
            (info[kCGWindowIsOnscreen as String] as? Bool ?? false || hasTitle(info)) &&
            isReasonablySized(info)
        }.count
    }

    private static func hasTitle(_ info: [String: Any]) -> Bool {
        !((info[kCGWindowName as String] as? String) ?? "").isEmpty
    }

    static func isReasonablySized(_ info: [String: Any]) -> Bool {
        guard let b = info[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
        return (b["Width"] ?? 0) >= 40 && (b["Height"] ?? 0) >= 40
    }
}

/// Screen helpers bridging Cocoa (bottom-left) and Accessibility (top-left) space.
enum Screens {
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    static func axFrame(_ s: NSScreen) -> CGRect {
        SnapGeometry.flip(s.frame, primaryHeight: primaryHeight)
    }

    static func axVisibleFrame(_ s: NSScreen) -> CGRect {
        SnapGeometry.flip(s.visibleFrame, primaryHeight: primaryHeight)
    }

    /// Screen containing a top-left-origin point.
    static func screen(atAX point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { axFrame($0).contains(point) }
    }

    /// Screen with the largest overlap with a top-left-origin rect.
    static func screen(forAX rect: CGRect) -> NSScreen? {
        NSScreen.screens.max { a, b in
            area(axFrame(a).intersection(rect)) < area(axFrame(b).intersection(rect))
        } ?? NSScreen.main
    }

    static var mouseAX: CGPoint {
        SnapGeometry.flip(NSEvent.mouseLocation, primaryHeight: primaryHeight)
    }

    static func cocoaRect(fromAX rect: CGRect) -> CGRect {
        SnapGeometry.flip(rect, primaryHeight: primaryHeight)
    }

    private static func area(_ r: CGRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }
}

/// Dock inspection.
enum Dock {
    static var pid: pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
    }

    /// Running app represented by the Dock icon under a top-left-origin point, if any.
    static func app(at point: CGPoint) -> NSRunningApplication? {
        guard let dockPID = pid, let el = AX.element(at: point), AX.pid(el) == dockPID,
              AX.string(el, kAXSubroleAttribute) == "AXApplicationDockItem" else { return nil }
        if let url = AX.value(el, kAXURLAttribute) as? URL {
            let path = url.standardizedFileURL.path
            if let match = NSWorkspace.shared.runningApplications.first(where: {
                $0.bundleURL?.standardizedFileURL.path == path
            }) { return match }
        }
        let title = AX.string(el, kAXTitleAttribute)
        return NSWorkspace.shared.runningApplications.first {
            $0.activationPolicy == .regular && $0.localizedName == title
        }
    }

    /// Frame (top-left origin) of the Dock item under the point.
    static func itemFrame(at point: CGPoint) -> CGRect? {
        guard let dockPID = pid, let el = AX.element(at: point), AX.pid(el) == dockPID else { return nil }
        return AX.frame(el)
    }
}
