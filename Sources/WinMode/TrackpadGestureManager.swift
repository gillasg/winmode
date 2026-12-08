import AppKit
import WinModeCore

/// Three-finger vertical swipes → Show Desktop / restore.
///
/// Raw finger frames are read from the system MultitouchSupport framework (loaded
/// dynamically; if it is missing the module simply does nothing). The gesture is
/// observed, never blocked, so macOS still performs its own action for a swipe up
/// (Mission Control) when the desktop is not being shown.
///
/// Hiding is done by asking each app to hide, which is the same thing the Finder's
/// "Hide Others" does and restores exactly. Apps that refuse (they stay on screen)
/// fall back to minimizing their windows, so the desktop is always empty afterwards.
final class TrackpadGestureManager: FeatureModule {
    private(set) var isRunning = false
    private var machine = ShowDesktopStateMachine<pid_t>()
    private var previousFrontmost: pid_t?
    /// Windows that had to be minimized because their app ignored `hide()`.
    private var minimizedFallback: Set<CGWindowID> = []
    private var isRestoring = false
    private var unhideToken: NSObjectProtocol?
    private var retryWorkItem: DispatchWorkItem?

    func start() {
        guard MultitouchBridge.shared.start(handler: { [weak self] swipe in
            DispatchQueue.main.async { self?.handle(swipe) }
        }) else {
            NSLog("WinMode: multitouch unavailable; trackpad gestures disabled")
            scheduleRetry()
            return
        }
        isRunning = true
        unhideToken = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didUnhideApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // Something else brought a window back: the recorded set is now stale.
            guard let self, !self.isRestoring, self.machine.isDesktopShown else { return }
            self.machine.reset()
        }
    }

    func stop() {
        isRunning = false
        retryWorkItem?.cancel()
        retryWorkItem = nil
        MultitouchBridge.shared.stop()
        if let token = unhideToken { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        unhideToken = nil
        if machine.isDesktopShown { restore(machine.hiddenKeys) }
        machine.reset()
    }

    /// The trackpad can be asleep when WinMode launches; try again shortly after.
    private func scheduleRetry() {
        retryWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.isRunning else { return }
            self.start()
        }
        retryWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: item)
    }

    private func handle(_ swipe: SwipeDirection) {
        NSLog("WinMode: three-finger swipe \(swipe == .down ? "down" : "up")")
        switch machine.handle(swipe, visibleWindows: visibleAppPIDs()) {
        case .hide(let pids):
            previousFrontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
            hide(pids)
        case .restore(let pids):
            restore(pids)
        case .passThrough, .none:
            break // macOS handles swipe up (Mission Control) on its own.
        }
    }

    // MARK: Show Desktop

    private func hide(_ pids: [pid_t]) {
        minimizedFallback = []
        for pid in pids {
            guard let app = NSRunningApplication(processIdentifier: pid) else { continue }
            if !app.hide() { minimizeWindows(of: pid) }
        }
        // Apps that accept -hide but stay visible (a few Electron builds do) are
        // collapsed to minimized windows a moment later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, self.machine.isDesktopShown else { return }
            let stillVisible = Set(self.visibleAppPIDs())
            for pid in pids where stillVisible.contains(pid) { self.minimizeWindows(of: pid) }
        }
    }

    private func restore(_ pids: [pid_t]) {
        isRestoring = true
        for pid in pids {
            guard let app = NSRunningApplication(processIdentifier: pid) else { continue }
            if app.isHidden { app.unhide() }
        }
        if !minimizedFallback.isEmpty {
            for pid in pids {
                for window in Windows.of(pid: pid) where minimizedFallback.contains(window.windowID) {
                    AX.set(window.element, kAXMinimizedAttribute, kCFBooleanFalse)
                }
            }
            minimizedFallback = []
        }
        if let front = previousFrontmost, let app = NSRunningApplication(processIdentifier: front) {
            app.activate()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.isRestoring = false
        }
    }

    private func minimizeWindows(of pid: pid_t) {
        for window in Windows.of(pid: pid) where !window.isMinimized {
            minimizedFallback.insert(window.windowID)
            window.minimize()
        }
    }

    /// Regular apps that currently have at least one real window on screen, front to back.
    private func visibleAppPIDs() -> [pid_t] {
        let own = ProcessInfo.processInfo.processIdentifier
        let entries = Windows.onScreenEntries()
        let counts = WindowCensus.countsByOwner(entries.map(\.facts), owner: { entries[$0].owner })
        var seen = Set<pid_t>()
        var pids: [pid_t] = []
        for entry in entries where counts[entry.owner, default: 0] > 0 {
            let pid = entry.owner
            guard pid != own, seen.insert(pid).inserted,
                  let app = NSRunningApplication(processIdentifier: pid),
                  app.activationPolicy == .regular, !app.isHidden else { continue }
            pids.append(pid)
        }
        return pids
    }
}

/// Minimal dynamic binding to MultitouchSupport.framework.
final class MultitouchBridge {
    static let shared = MultitouchBridge()

    private typealias Device = UnsafeMutableRawPointer
    fileprivate typealias ContactCallback = @convention(c)
        (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias Register = @convention(c) (Device?, ContactCallback?) -> Void
    private typealias StartFn = @convention(c) (Device?, Int32) -> Void
    private typealias StopFn = @convention(c) (Device?) -> Void

    private var handle: UnsafeMutableRawPointer?
    private var devices: [Device] = []
    private var deviceList: CFArray?
    fileprivate var onSwipe: ((SwipeDirection) -> Void)?
    fileprivate var recognizer = ThreeFingerSwipeRecognizer()
    fileprivate let lock = NSLock()

    private func symbol<T>(_ name: String, as: T.Type) -> T? {
        guard let handle, let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: T.self)
    }

    func start(handler: @escaping (SwipeDirection) -> Void) -> Bool {
        if handle == nil {
            handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY)
        }
        guard let createList = symbol("MTDeviceCreateList", as: CreateList.self),
              let register = symbol("MTRegisterContactFrameCallback", as: Register.self),
              let startDevice = symbol("MTDeviceStart", as: StartFn.self),
              let list = createList()?.takeRetainedValue() else { return false }
        stop()
        lock.lock(); onSwipe = handler; recognizer = ThreeFingerSwipeRecognizer(); lock.unlock()
        deviceList = list
        for i in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            register(device, multitouchFrameCallback)
            startDevice(device, 0)
            devices.append(device)
        }
        return !devices.isEmpty
    }

    func stop() {
        if let stopDevice = symbol("MTDeviceStop", as: StopFn.self),
           let unregister = symbol("MTUnregisterContactFrameCallback", as: Register.self) {
            for device in devices {
                unregister(device, multitouchFrameCallback)
                stopDevice(device)
            }
        }
        devices = []
        deviceList = nil
        lock.lock(); onSwipe = nil; lock.unlock()
    }
}

/// Layout of one finger record in MultitouchSupport frames (stable for many releases).
private let fingerStride = 96
private let fingerStateOffset = 20
private let fingerNormalizedYOffset = 36

/// Finger states reported by the framework. 3 and 4 mean the finger is on the glass;
/// 5 to 7 are lift-off, hovering and out-of-range records.
private let touchingStates: Set<Int32> = [3, 4]

private func multitouchFrameCallback(_ device: UnsafeMutableRawPointer?, _ data: UnsafeMutableRawPointer?,
                                     _ count: Int32, _ timestamp: Double, _ frame: Int32) -> Int32 {
    let bridge = MultitouchBridge.shared
    let n = Int(count)

    var positions: [Double] = []
    var rawPositions: [Double] = []
    if let data, n > 0 {
        for i in 0..<n {
            let base = i * fingerStride
            let y = Double(data.load(fromByteOffset: base + fingerNormalizedYOffset, as: Float.self))
            guard y.isFinite, y >= -0.5, y <= 1.5 else { continue }
            rawPositions.append(y)
            let state = data.load(fromByteOffset: base + fingerStateOffset, as: Int32.self)
            if touchingStates.contains(state) { positions.append(y) }
        }
    }

    // If the record layout differs from the expected one, fall back to counting every
    // finger: the gesture still works, it just cannot filter lift-off records.
    let active = positions.isEmpty ? rawPositions : positions
    let averageY = active.isEmpty ? 0 : active.reduce(0, +) / Double(active.count)

    bridge.lock.lock()
    let swipe = bridge.recognizer.feed(fingerCount: active.count, averageY: averageY,
                                       timestamp: timestamp)
    let handler = bridge.onSwipe
    bridge.lock.unlock()
    if let swipe { handler?(swipe) }
    return 0
}
