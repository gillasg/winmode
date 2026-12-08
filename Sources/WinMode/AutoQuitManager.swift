import AppKit
import ApplicationServices
import WinModeCore

extension Notification.Name {
    /// Posted after a window was closed through WinMode's own UI (the Dock preview shelf),
    /// with the owning process in `userInfo["pid"]`. After the last window this makes the
    /// app quit exactly as if its red button had been clicked in the window.
    static let winModeWindowDidClose = Notification.Name("WinModeWindowDidClose")
    static let winModeWindowPIDKey = "pid"
}

/// Terminates an app once its last window closes (Windows-style), honouring the
/// exclude list. Finder can never be quit.
///
/// Reliability comes from three independent sources:
/// 1. Accessibility notifications for window creation and destruction.
/// 2. A cheap window-server poll that notices a drop to zero even when an app's
///    Accessibility tree goes stale (common for Chromium-based apps).
/// 3. An explicit notice from WinMode's own close buttons.
///
/// Whether a window is "real" is decided by `WindowCensus`, which ignores the hidden,
/// transparent and zero-size helper windows that Electron apps keep around.
final class AutoQuitManager: FeatureModule {
    private let settings: AppSettings
    private var observers: [pid_t: AXObserver] = [:]
    private var contexts: [pid_t: PIDBox] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []
    private var notificationTokens: [NSObjectProtocol] = []
    private var pollTimer: Timer?
    private var sweepTimer: Timer?
    /// Last known number of real on-screen windows per app, for the polling fallback.
    private var onScreenCounts: [pid_t: Int] = [:]
    /// Apps that have had a real window since WinMode started watching. Apps that were
    /// already windowless (or are still starting up) are never quit.
    private var sawWindows: Set<pid_t> = []
    private var evaluationsInFlight: Set<pid_t> = []
    private(set) var isRunning = false

    init(settings: AppSettings) { self.settings = settings }

    final class PIDBox {
        let pid: pid_t
        weak var owner: AutoQuitManager?
        init(_ pid: pid_t, _ owner: AutoQuitManager) { self.pid = pid; self.owner = owner }
    }

    func start() {
        isRunning = true
        NSWorkspace.shared.runningApplications.forEach(observe)
        let nc = NSWorkspace.shared.notificationCenter
        workspaceTokens = [
            nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] n in
                guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                // Give the app a moment to create its accessibility hierarchy.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.observe(app) }
            },
            nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
                guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.unobserve(app.processIdentifier)
            },
            // Activation is the first moment a lazily built (Chromium/Electron)
            // accessibility tree can be inspected.
            nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
                guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.observe(app)
                self?.refreshWindows(pid: app.processIdentifier)
            }
        ]
        notificationTokens = [
            NotificationCenter.default.addObserver(forName: .winModeWindowDidClose, object: nil, queue: .main) { [weak self] n in
                guard let pid = n.userInfo?[Notification.Name.winModeWindowPIDKey] as? pid_t else { return }
                self?.sawWindows.insert(pid)
                self?.scheduleEvaluation(pid: pid, after: 0.15)
            }
        ]
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.pollWindowCounts()
        }
        // Slower safety net for apps whose Accessibility notifications stopped arriving
        // (Chromium rebuilds its tree after it has been idle).
        sweepTimer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { [weak self] _ in
            self?.sweepWindowlessApps()
        }
        onScreenCounts = Windows.onScreenRealCounts().filter { observers[$0.key] != nil }
    }

    func stop() {
        isRunning = false
        workspaceTokens.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        notificationTokens.forEach { NotificationCenter.default.removeObserver($0) }
        workspaceTokens = []
        notificationTokens = []
        pollTimer?.invalidate()
        pollTimer = nil
        sweepTimer?.invalidate()
        sweepTimer = nil
        evaluationsInFlight.removeAll()
        onScreenCounts = [:]
        Array(observers.keys).forEach(unobserve)
    }

    // MARK: Observation

    private func observe(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard isRunning, app.activationPolicy == .regular, observers[pid] == nil,
              pid != ProcessInfo.processInfo.processIdentifier,
              !AutoQuitRules.permanentExclusions.contains(app.bundleIdentifier ?? "") else { return }

        var observer: AXObserver?
        guard AXObserverCreate(pid, autoQuitCallback, &observer) == .success, let observer else { return }
        let box = PIDBox(pid, self)
        let ctx = Unmanaged.passUnretained(box).toOpaque()
        let appElement = AXUIElementCreateApplication(pid)
        AXObserverAddNotification(observer, appElement, kAXWindowCreatedNotification as CFString, ctx)
        for window in AX.elements(appElement, kAXWindowsAttribute) {
            AXObserverAddNotification(observer, window, kAXUIElementDestroyedNotification as CFString, ctx)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        observers[pid] = observer
        contexts[pid] = box
        let onScreen = WindowCensus.count(Windows.onScreenFacts(pid: pid))
        onScreenCounts[pid] = onScreen
        if onScreen > 0 || Windows.axRealWindowCount(pid: pid) > 0 { sawWindows.insert(pid) }
    }

    /// Adds destruction observers for windows the app has right now (duplicates are
    /// ignored by the Accessibility API).
    private func refreshWindows(pid: pid_t) {
        guard isRunning, let observer = observers[pid], let box = contexts[pid] else { return }
        let ctx = Unmanaged.passUnretained(box).toOpaque()
        let appElement = AXUIElementCreateApplication(pid)
        let windows = AX.elements(appElement, kAXWindowsAttribute)
        for window in windows {
            AXObserverAddNotification(observer, window, kAXUIElementDestroyedNotification as CFString, ctx)
        }
        if Windows.axRealWindowCount(pid: pid) > 0 { sawWindows.insert(pid) }
    }

    private func unobserve(_ pid: pid_t) {
        if let observer = observers.removeValue(forKey: pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        contexts[pid] = nil
        onScreenCounts[pid] = nil
        sawWindows.remove(pid)
        evaluationsInFlight.remove(pid)
    }

    fileprivate func handle(_ notification: String, element: AXUIElement, pid: pid_t) {
        guard observers[pid] != nil, contexts[pid] != nil else { return }
        if notification == kAXWindowCreatedNotification as String {
            // The notification's element is the application, not the new window, so
            // re-attach destruction observers for everything the app now owns.
            refreshWindows(pid: pid)
            return
        }
        // A window went away; check after the app has settled (sheets, tab merges, etc.).
        scheduleEvaluation(pid: pid, after: 0.4)
    }

    // MARK: Evaluation

    /// Cheap fallback: one window-server pass, no Accessibility messaging. A count that
    /// drops from a positive number to zero means a window close may have been missed.
    private func pollWindowCounts() {
        guard isRunning else { return }
        let current = Windows.onScreenRealCounts()
        for (pid, previous) in onScreenCounts where previous > 0 && (current[pid] ?? 0) == 0 {
            scheduleEvaluation(pid: pid, after: 0)
        }
        for pid in observers.keys {
            onScreenCounts[pid] = current[pid] ?? 0
            if (current[pid] ?? 0) > 0 { sawWindows.insert(pid) }
        }
    }

    /// Rebuilds observers and re-checks apps that have nothing on screen. Their windows may
    /// be minimized, on another Space, or simply invisible to a stale Accessibility tree.
    private func sweepWindowlessApps() {
        guard isRunning else { return }
        let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
        for pid in observers.keys where pid != frontmost {
            guard (onScreenCounts[pid] ?? 0) == 0 else { continue }
            if Windows.axRealWindowCount(pid: pid) == 0 {
                scheduleEvaluation(pid: pid, after: 0)
            } else {
                sawWindows.insert(pid)
                refreshWindows(pid: pid)
            }
        }
    }

    private func scheduleEvaluation(pid: pid_t, after delay: TimeInterval) {
        guard isRunning, observers[pid] != nil, evaluationsInFlight.insert(pid).inserted else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.isRunning else { return }
            self.evaluationsInFlight.remove(pid)
            self.evaluate(pid: pid)
        }
    }

    private func evaluate(pid: pid_t) {
        guard isRunning, let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
              observers[pid] != nil,
              !settings.autoQuitRules.isExcluded(app.bundleIdentifier) else { return }

        let accessibilityCount = Windows.axRealWindowCount(pid: pid)
        let facts = Windows.onScreenFacts(pid: pid)
        let onScreenCount = WindowCensus.count(facts)
        onScreenCounts[pid] = onScreenCount
        let remaining = WindowCensus.remainingWindows(accessibility: accessibilityCount, onScreen: onScreenCount)
        if remaining > 0 { sawWindows.insert(pid); return }
        // Never quit an app that has not had a window while WinMode was watching: it may
        // still be starting up, and a launch that takes a second or two is normal.
        guard sawWindows.contains(pid) else { return }

        let qualified = settings.autoQuitRules.shouldQuit(
            bundleID: app.bundleIdentifier,
            remainingWindows: remaining,
            ownBundleID: Bundle.main.bundleIdentifier)
        guard qualified else { return }

        app.terminate()
        // Some Electron apps ignore the graceful request until their helper process
        // exits. If the app is provably windowless a moment later, insist.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.forceIfStillWindowless(pid: pid)
        }
    }

    private func forceIfStillWindowless(pid: pid_t) {
        guard isRunning, let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return }
        let remaining = WindowCensus.remainingWindows(
            accessibility: Windows.axRealWindowCount(pid: pid),
            onScreen: WindowCensus.count(Windows.onScreenFacts(pid: pid)))
        guard remaining == 0,
              settings.autoQuitRules.shouldQuit(bundleID: app.bundleIdentifier, remainingWindows: 0,
                                                ownBundleID: Bundle.main.bundleIdentifier) else { return }
        app.forceTerminate()
    }
}

private func autoQuitCallback(_ observer: AXObserver, _ element: AXUIElement,
                              _ notification: CFString, _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let box = Unmanaged<AutoQuitManager.PIDBox>.fromOpaque(refcon).takeUnretainedValue()
    box.owner?.handle(notification as String, element: element, pid: box.pid)
}
