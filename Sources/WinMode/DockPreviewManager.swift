import AppKit
import SwiftUI

/// Shows a frosted-glass popover with live thumbnails of every window of the
/// running app whose Dock icon is hovered.
final class DockPreviewManager: FeatureModule {
    private(set) var isRunning = false
    private var timer: Timer?
    private let panel = GlassPanel(material: .popover, cornerRadius: 14)
    private let model = DockPreviewModel()

    private var candidatePID: pid_t?
    private var candidateSince = Date.distantPast
    private var shownPID: pid_t?
    private var lastInside = Date()

    private let hoverDelay: TimeInterval = 0.35
    private let hideGrace: TimeInterval = 0.3

    init() {
        model.onDismiss = { [weak self] in self?.hide() }
        model.onChange = { [weak self] in self?.reload() }
        panel.setRoot(DockPreviewPopover(model: model))
    }

    func start() {
        isRunning = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in self?.tick() }
    }

    func stop() {
        isRunning = false
        timer?.invalidate()
        timer = nil
        hide()
    }

    private func tick() {
        let mouse = NSEvent.mouseLocation
        if panel.isVisible, panel.frame.insetBy(dx: -6, dy: -6).contains(mouse) {
            lastInside = Date()
            return
        }
        // Skip the Accessibility hit-test unless the pointer is near a screen edge where the Dock lives.
        let nearEdge = NSScreen.screens.contains { s in
            s.frame.contains(mouse) && !s.visibleFrame.insetBy(dx: 2, dy: 2).contains(mouse)
        }
        let app = nearEdge ? Dock.app(at: Screens.mouseAX) : nil

        if let app, app.activationPolicy == .regular {
            lastInside = Date()
            let pid = app.processIdentifier
            if pid == shownPID { return }
            if candidatePID != pid { candidatePID = pid; candidateSince = Date(); return }
            if Date().timeIntervalSince(candidateSince) >= (shownPID == nil ? hoverDelay : 0) {
                show(app)
            }
        } else {
            candidatePID = nil
            if panel.isVisible, Date().timeIntervalSince(lastInside) > hideGrace { hide() }
        }
    }

    private func show(_ app: NSRunningApplication) {
        let windows = Windows.of(pid: app.processIdentifier)
        guard !windows.isEmpty else { hide(); return }
        shownPID = app.processIdentifier
        model.load(app: app, windows: windows)
        position(anchor: Dock.itemFrame(at: Screens.mouseAX))
        panel.orderFrontRegardless()
        captureThumbnails(windows)
    }

    private func reload() {
        guard let pid = shownPID, let app = NSRunningApplication(processIdentifier: pid) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.shownPID == pid else { return }
            let windows = Windows.of(pid: pid)
            if windows.isEmpty { self.hide(); return }
            self.model.load(app: app, windows: windows)
            self.position(anchor: Dock.itemFrame(at: Screens.mouseAX) ?? self.lastAnchor)
            self.captureThumbnails(windows)
        }
    }

    private func captureThumbnails(_ windows: [WindowRef]) {
        model.showsQuickActions = AppSettings.shared.isActive(.dockPreviewQuickActions)
        guard AppSettings.shared.isActive(.dockPreviewThumbnails) else { model.thumbnails = [:]; return }
        let pid = shownPID
        WindowThumbnailer.capture(windowIDs: windows.filter { !$0.isMinimized }.map(\.windowID),
                                  maxSize: DockPreviewPopover.thumbSize) { [weak self] images in
            guard let self, self.shownPID == pid else { return }
            self.model.thumbnails.merge(images) { $1 }
        }
    }

    private var lastAnchor: CGRect?

    private func position(anchor: CGRect?) {
        let size = panel.fittingSize
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let item = anchor.map(Screens.cocoaRect(fromAX:))
            ?? CGRect(x: mouse.x - 20, y: mouse.y - 20, width: 40, height: 40)
        lastAnchor = anchor
        let vf = screen.visibleFrame, gap: CGFloat = 8
        var origin: CGPoint
        if item.minX >= vf.maxX - 4 {            // Dock on the right
            origin = CGPoint(x: item.minX - size.width - gap, y: item.midY - size.height / 2)
        } else if item.maxX <= vf.minX + 4 {     // Dock on the left
            origin = CGPoint(x: item.maxX + gap, y: item.midY - size.height / 2)
        } else {                                  // Dock at the bottom
            origin = CGPoint(x: item.midX - size.width / 2, y: item.maxY + gap)
        }
        origin.x = min(max(origin.x, vf.minX + gap), vf.maxX - size.width - gap)
        origin.y = min(max(origin.y, screen.frame.minY + gap), vf.maxY - size.height - gap)
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
    }

    private func hide() {
        panel.orderOut(nil)
        shownPID = nil
        candidatePID = nil
        model.thumbnails = [:]
    }
}

final class DockPreviewModel: ObservableObject {
    @Published var appName = ""
    @Published var icon: NSImage?
    @Published var windows: [WindowRef] = []
    @Published var thumbnails: [CGWindowID: NSImage] = [:]
    @Published var showsQuickActions = true
    private(set) weak var app: NSRunningApplication?
    var onDismiss: () -> Void = {}
    var onChange: () -> Void = {}

    func load(app: NSRunningApplication, windows: [WindowRef]) {
        self.app = app
        appName = app.localizedName ?? ""
        icon = app.icon
        self.windows = windows
    }
}
