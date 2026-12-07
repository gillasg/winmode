import AppKit
import ApplicationServices
import WinModeCore

/// Terminates an app once its last window closes (Windows-style), honouring the
/// exclude list. Finder can never be quit.
final class AutoQuitManager: FeatureModule {
    private let settings: AppSettings
    private var observers: [pid_t: AXObserver] = [:]
    private var contexts: [pid_t: PIDBox] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []
    private(set) var isRunning = false

    init(settings: AppSettings) { self.settings = settings }

    final class PIDBox { let pid: pid_t; weak var owner: AutoQuitManager?
        init(_ pid: pid_t, _ owner: AutoQuitManager) { self.pid = pid; self.owner = owner } }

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
            }
        ]
    }

    func stop() {
        isRunning = false
        workspaceTokens.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        workspaceTokens = []
        Array(observers.keys).forEach(unobserve)
    }

    private func observe(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard isRunning, app.activationPolicy == .regular, observers[pid] == nil,
              pid != ProcessInfo.processInfo.processIdentifier,
              !AutoQuitRules.permanentExclusions.contains(app.bundleIdentifier ?? "") else { return }

        var observer: AXObserver?
        guard AXObserverCreate(pid, autoQuitCallback, &observer) == .success, let observer else { return }
        let box = PIDBox(pid, self)
        let ctx = Unmanaged.passUnretained(box).toOpaque()
        let appEl = AXUIElementCreateApplication(pid)
        AXObserverAddNotification(observer, appEl, kAXWindowCreatedNotification as CFString, ctx)
        for win in AX.elements(appEl, kAXWindowsAttribute) {
            AXObserverAddNotification(observer, win, kAXUIElementDestroyedNotification as CFString, ctx)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
        contexts[pid] = box
    }

    private func unobserve(_ pid: pid_t) {
        if let obs = observers.removeValue(forKey: pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .defaultMode)
        }
        contexts[pid] = nil
    }

    fileprivate func handle(_ notification: String, element: AXUIElement, pid: pid_t) {
        guard let observer = observers[pid], let box = contexts[pid] else { return }
        if notification == kAXWindowCreatedNotification as String {
            let ctx = Unmanaged.passUnretained(box).toOpaque()
            AXObserverAddNotification(observer, element, kAXUIElementDestroyedNotification as CFString, ctx)
            return
        }
        // A window went away; check after the app has settled (sheets, tab merges, etc.).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.evaluate(pid: pid)
        }
    }

    private func evaluate(pid: pid_t) {
        guard isRunning, let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
              !app.isHidden else { return }
        let axCount = Windows.of(pid: pid).count
        let cgCount = Windows.countAllSpaces(pid: pid)
        let remaining = max(axCount, cgCount)
        if settings.autoQuitRules.shouldQuit(bundleID: app.bundleIdentifier, remainingWindows: remaining,
                                             ownBundleID: Bundle.main.bundleIdentifier) {
            app.terminate()
        }
    }
}

private func autoQuitCallback(_ observer: AXObserver, _ element: AXUIElement,
                              _ notification: CFString, _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let box = Unmanaged<AutoQuitManager.PIDBox>.fromOpaque(refcon).takeUnretainedValue()
    box.owner?.handle(notification as String, element: element, pid: box.pid)
}
