import AppKit
import Carbon.HIToolbox
import WinModeCore

/// Option+Tab cycles through individual windows (not apps).
/// While open: Tab / Shift+Tab or arrows move, W closes, M minimizes, Esc cancels,
/// releasing Option (or Return) switches.
final class WindowSwitcherManager: FeatureModule {
    private(set) var isRunning = false
    private let panel = GlassPanel(material: .hudWindow, cornerRadius: 18)
    private let model = SwitcherModel()

    static let excludedBundleIDs: Set<String> = ["com.apple.dock", "com.apple.notificationcenterui",
                                                 "com.apple.controlcenter", "com.apple.WindowManager"]

    init() {
        model.onPick = { [weak self] index in
            self?.model.selection = index
            self?.commit()
        }
        panel.setRoot(WindowSwitcherHUD(model: model))
    }

    func start() {
        isRunning = true
        EventTap.shared.add(self) { [weak self] type, event in self?.handle(type, event) ?? false }
    }

    func stop() {
        isRunning = false
        EventTap.shared.remove(self)
        close()
    }

    private var isOpen: Bool { panel.isVisible }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let key = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let option = event.flags.contains(.maskAlternate)
        switch type {
        case .keyDown:
            if key == kVK_Tab, option,
               event.flags.intersection([.maskCommand, .maskControl]).isEmpty {
                let step = event.flags.contains(.maskShift) ? -1 : 1
                DispatchQueue.main.async { self.isOpen ? self.move(step) : self.open() }
                return true
            }
            guard isOpen else { return false }
            DispatchQueue.main.async {
                switch key {
                case kVK_Escape: self.close()
                case kVK_Return: self.commit()
                case kVK_LeftArrow: self.move(-1)
                case kVK_RightArrow: self.move(1)
                case kVK_ANSI_W: self.act { $0.close() }
                case kVK_ANSI_M: self.act { $0.minimize() }
                default: break
                }
            }
            return true
        case .keyUp:
            return isOpen
        case .flagsChanged:
            if isOpen, !option { DispatchQueue.main.async { self.commit() } }
            return false
        default:
            return false
        }
    }

    // MARK: Actions

    private func open() {
        let items = Self.collect()
        guard !items.isEmpty else { return }
        model.items = items
        model.thumbnails = [:]
        model.selection = WindowSwitcherOrdering.initialSelection(count: items.count)
        layout()
        panel.orderFrontRegardless()
        WindowThumbnailer.capture(windowIDs: items.filter { !$0.window.isMinimized }.map(\.window.windowID),
                                  maxSize: WindowSwitcherHUD.thumbSize) { [weak self] images in
            guard let self, self.isOpen else { return }
            self.model.thumbnails = images
        }
    }

    private func layout() {
        let size = panel.fittingSize
        guard let screen = Screens.screen(atAX: Screens.mouseAX) ?? NSScreen.main else { return }
        let vf = screen.visibleFrame
        panel.setFrame(CGRect(x: vf.midX - size.width / 2, y: vf.midY - size.height / 2,
                              width: size.width, height: size.height), display: true)
    }

    private func move(_ step: Int) {
        model.selection = WindowSwitcherOrdering.move(model.selection, by: step, count: model.items.count)
    }

    private func act(_ action: (WindowRef) -> Void) {
        guard model.items.indices.contains(model.selection) else { return }
        action(model.items[model.selection].window)
        model.items.remove(at: model.selection)
        if model.items.isEmpty { close(); return }
        model.selection = min(model.selection, model.items.count - 1)
        DispatchQueue.main.async { self.layout() }
    }

    private func commit() {
        let target = model.items.indices.contains(model.selection) ? model.items[model.selection].window : nil
        close()
        target?.raise()
    }

    private func close() {
        panel.orderOut(nil)
        model.items = []
        model.thumbnails = [:]
    }

    /// All switchable windows, ordered front-to-back with minimized ones last.
    static func collect() -> [SwitcherItem] {
        var zIndex: [CGWindowID: Int] = [:]
        for (i, info) in Windows.onScreenInfo().enumerated() where (info[kCGWindowLayer as String] as? Int) == 0 {
            if let id = info[kCGWindowNumber as String] as? CGWindowID { zIndex[id] = i }
        }
        var refs: [CGWindowID: (WindowRef, NSRunningApplication)] = [:]
        var candidates: [SwitcherCandidate] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            for w in Windows.of(pid: app.processIdentifier) {
                let size = AX.frame(w.element)?.size ?? .zero
                refs[w.windowID] = (w, app)
                candidates.append(SwitcherCandidate(
                    windowID: w.windowID, pid: w.pid, bundleID: app.bundleIdentifier, title: w.title,
                    zIndex: app.isHidden || w.isMinimized ? nil : zIndex[w.windowID],
                    size: size, isMinimized: w.isMinimized))
            }
        }
        let ordered = WindowSwitcherOrdering.order(candidates,
                                                   excludingPID: ProcessInfo.processInfo.processIdentifier,
                                                   excludedBundleIDs: excludedBundleIDs)
        return ordered.compactMap { c in
            refs[c.windowID].map { SwitcherItem(window: $0.0, appName: $0.1.localizedName ?? "", icon: $0.1.icon) }
        }
    }
}

struct SwitcherItem: Identifiable {
    let window: WindowRef
    let appName: String
    let icon: NSImage?
    var id: CGWindowID { window.windowID }
}

final class SwitcherModel: ObservableObject {
    @Published var items: [SwitcherItem] = []
    @Published var thumbnails: [CGWindowID: NSImage] = [:]
    @Published var selection = 0
    var onPick: (Int) -> Void = { _ in }
}
