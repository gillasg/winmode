import AppKit
import WinModeCore

/// Three-finger vertical swipes → Show Desktop / restore.
///
/// Raw finger frames are read from the system MultitouchSupport framework (loaded
/// dynamically; if it is missing the module simply does nothing). The gesture is
/// observed, never blocked, so macOS still performs its own action for swipe up
/// (Mission Control) when the desktop is not being shown.
final class TrackpadGestureManager: FeatureModule {
    private(set) var isRunning = false
    private var machine = ShowDesktopStateMachine<pid_t>()
    private var previousFrontmost: pid_t?
    private var isRestoring = false
    private var unhideToken: NSObjectProtocol?

    func start() {
        guard MultitouchBridge.shared.start(handler: { [weak self] swipe in
            DispatchQueue.main.async { self?.handle(swipe) }
        }) else {
            NSLog("WinMode: multitouch unavailable; trackpad gestures disabled")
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
        MultitouchBridge.shared.stop()
        if let token = unhideToken { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        unhideToken = nil
    }

    private func handle(_ swipe: SwipeDirection) {
        switch machine.handle(swipe, visibleWindows: visibleAppPIDs()) {
        case .hide(let pids):
            previousFrontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
            pids.compactMap(NSRunningApplication.init(processIdentifier:)).forEach { $0.hide() }
        case .restore(let pids):
            isRestoring = true
            pids.compactMap(NSRunningApplication.init(processIdentifier:)).forEach { $0.unhide() }
            if let front = previousFrontmost { NSRunningApplication(processIdentifier: front)?.activate() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.isRestoring = false }
        case .passThrough, .none:
            break // macOS handles swipe up (Mission Control) on its own.
        }
    }

    /// Regular apps that currently have at least one normal window on screen, front to back.
    private func visibleAppPIDs() -> [pid_t] {
        let own = ProcessInfo.processInfo.processIdentifier
        return Windows.onScreenInfo().compactMap { info -> pid_t? in
            guard (info[kCGWindowLayer as String] as? Int) == 0, Windows.isReasonablySized(info),
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != own,
                  let app = NSRunningApplication(processIdentifier: pid),
                  app.activationPolicy == .regular, !app.isHidden else { return nil }
            return pid
        }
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
private let fingerNormalizedYOffset = 36

private func multitouchFrameCallback(_ device: UnsafeMutableRawPointer?, _ data: UnsafeMutableRawPointer?,
                                     _ count: Int32, _ timestamp: Double, _ frame: Int32) -> Int32 {
    let bridge = MultitouchBridge.shared
    let n = Int(count)
    var sumY: Double = 0
    if let data, n > 0 {
        for i in 0..<n {
            sumY += Double(data.load(fromByteOffset: i * fingerStride + fingerNormalizedYOffset, as: Float.self))
        }
    }
    bridge.lock.lock()
    let swipe = bridge.recognizer.feed(fingerCount: n, averageY: n > 0 ? sumY / Double(n) : 0)
    let handler = bridge.onSwipe
    bridge.lock.unlock()
    if let swipe { handler?(swipe) }
    return 0
}
