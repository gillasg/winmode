import AppKit
import ApplicationServices
import WinModeCore

/// Maps an Accessibility window element to its CoreGraphics window number.
/// Widely used, stable private symbol in HIServices; there is no public equivalent.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Thin, typed wrapper over the C Accessibility API.
enum AX {
    /// Interactive paths (Dock clicks, traffic lights, drag snap) run on the event-tap
    /// thread, so their messages must fail fast instead of stalling the user's input
    /// behind a busy app. 50 ms is far below the 6 s default.
    static let interactiveTimeout: Float = 0.05

    static let systemWide: AXUIElement = {
        let element = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(element, interactiveTimeout)
        return element
    }()

    /// Caps how long messages to `element` may take. Cheap: this only sets a local timeout.
    @discardableResult
    static func limitTimeout(_ element: AXUIElement, _ timeout: Float = interactiveTimeout) -> AXUIElement {
        AXUIElementSetMessagingTimeout(element, timeout)
        return element
    }

    /// Application element with a bounded messaging timeout.
    static func app(_ pid: pid_t, timeout: Float = 0.25) -> AXUIElement {
        limitTimeout(AXUIElementCreateApplication(pid), timeout)
    }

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

    /// Element under a top-left-origin global point. The result carries the short
    /// interactive timeout so a busy app cannot hold the event tap.
    static func element(at point: CGPoint) -> AXUIElement? {
        var el: AXUIElement?
        let r = AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &el)
        guard r == .success, let el else { return nil }
        return limitTimeout(el)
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

    /// Toggles the native (separate Space) full screen mode.
    func toggleFullScreen() {
        AX.set(element, "AXFullScreen", AX.bool(element, "AXFullScreen") == true
               ? kCFBooleanFalse : kCFBooleanTrue)
    }

    func toggleMaximize() { WindowMaximizeManager.toggle(self) }
}

enum Windows {
    /// Standard windows of an app (current Space, including minimized ones).
    static func of(pid: pid_t) -> [WindowRef] {
        let app = AX.app(pid)
        return AX.elements(app, kAXWindowsAttribute).compactMap { make($0, pid: pid) }
    }

    static func make(_ el: AXUIElement, pid: pid_t, timeout: Float = 0.25) -> WindowRef? {
        AX.limitTimeout(el, timeout)
        guard AX.string(el, kAXSubroleAttribute) == (kAXStandardWindowSubrole as String),
              let id = AX.windowID(el) else { return nil }
        return WindowRef(element: el, pid: pid, windowID: id,
                         title: AX.string(el, kAXTitleAttribute) ?? "",
                         isMinimized: AX.bool(el, kAXMinimizedAttribute) ?? false)
    }

    /// The window that owns an arbitrary UI element.
    static func containing(_ el: AXUIElement) -> WindowRef? {
        AX.limitTimeout(el)
        guard let pid = AX.pid(el) else { return nil }
        if AX.string(el, kAXRoleAttribute) == (kAXWindowRole as String) {
            return make(el, pid: pid, timeout: AX.interactiveTimeout)
        }
        guard let win = AX.element(el, kAXWindowAttribute) else { return nil }
        return make(win, pid: pid, timeout: AX.interactiveTimeout)
    }

    /// The frontmost app's focused window. Only used off the event-tap path.
    static func focused() -> WindowRef? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AX.app(pid, timeout: AX.interactiveTimeout)
        guard let win = AX.element(app, kAXFocusedWindowAttribute) else { return nil }
        return make(win, pid: pid, timeout: AX.interactiveTimeout)
    }

    /// Real windows the way Accessibility sees them: standard windows on every Space,
    /// including minimized ones. Helper panels, sheets, dialogs and zero-size surfaces
    /// are not counted.
    static func axRealWindowCount(pid: pid_t) -> Int {
        let app = AX.app(pid)
        return AX.elements(app, kAXWindowsAttribute).reduce(0) { total, element in
            total + (isRealWindowElement(element) ? 1 : 0)
        }
    }

    private static func isRealWindowElement(_ element: AXUIElement) -> Bool {
        AX.limitTimeout(element, 0.25)
        guard AX.string(element, kAXRoleAttribute) == (kAXWindowRole as String),
              let frame = AX.frame(element),
              frame.width >= WindowCensus.minimumSide,
              frame.height >= WindowCensus.minimumSide else { return false }
        let subrole = AX.string(element, kAXSubroleAttribute) ?? ""
        if subrole == (kAXStandardWindowSubrole as String) { return true }
        // Some apps (mostly Chromium/Electron builds) expose real windows without a
        // subrole. Require a close button so utility panels are still ignored.
        return subrole.isEmpty && AX.element(element, kAXCloseButtonAttribute) != nil
    }

    /// Every window the app currently has on screen, in the plain form the census uses.
    static func onScreenFacts(pid: pid_t) -> [WindowFacts] {
        onScreenEntries().filter { $0.owner == pid }.map(\.facts)
    }

    /// One window-server pass over everything on screen right now.
    static func onScreenEntries() -> [(owner: pid_t, facts: WindowFacts)] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let infos = (CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]) ?? []
        return infos.compactMap { info in
            guard let owner = info[kCGWindowOwnerPID as String] as? pid_t else { return nil }
            let bounds = info[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
            let facts = WindowFacts(
                windowID: (info[kCGWindowNumber as String] as? CGWindowID) ?? 0,
                layer: (info[kCGWindowLayer as String] as? Int) ?? 0,
                bounds: CGRect(x: bounds["X"] ?? 0, y: bounds["Y"] ?? 0,
                               width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0),
                isOnscreen: (info[kCGWindowIsOnscreen as String] as? Bool) ?? true,
                alpha: (info[kCGWindowAlpha as String] as? Double) ?? 1,
                title: (info[kCGWindowName as String] as? String) ?? "")
            return (owner, facts)
        }
    }

    /// Real on-screen window counts for every process, from a single window-server pass.
    static func onScreenRealCounts() -> [pid_t: Int] {
        let entries = onScreenEntries()
        return WindowCensus.countsByOwner(entries.map(\.facts), owner: { entries[$0].owner })
    }

}

/// The window server's own description of what is on screen. Cheap to fetch and, unlike
/// Accessibility, it never waits on a busy app, so it is the pre-filter for click handling.
enum WindowStack {
    struct Entry {
        let pid: pid_t
        let windowID: CGWindowID
        let bounds: CGRect
    }

    /// Standard on-screen windows in front-to-back order, top-left-origin bounds.
    static func onScreen() -> [Entry] {
        Windows.onScreenEntries()
            .filter { $0.facts.layer == 0 && $0.facts.alpha > 0.01 && $0.facts.isOnscreen }
            .map { Entry(pid: $0.owner, windowID: $0.facts.windowID, bounds: $0.facts.bounds) }
    }

    /// Frontmost standard window whose frame contains `point`.
    static func topmost(at point: CGPoint) -> Entry? {
        onScreen().first { $0.bounds.contains(point) }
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

    /// Pure geometry check for the event tap. A click outside the Dock's screen edge
    /// returns `false` without a single Accessibility message.
    static func isPointInDockArea(_ point: CGPoint) -> Bool {
        guard let screen = Screens.screen(atAX: point) else { return false }
        return DockGeometry.isPointInDockArea(point,
                                              screenFrame: Screens.axFrame(screen),
                                              visibleFrame: Screens.axVisibleFrame(screen))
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
