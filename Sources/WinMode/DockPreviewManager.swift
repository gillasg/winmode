import AppKit
import SwiftUI
import WinModeCore

/// Shows a frosted-glass shelf with live thumbnails of every window of the running app
/// whose Dock icon is hovered. The strip is centred on that icon and clamped to the screen.
final class DockPreviewManager: FeatureModule {
    private(set) var isRunning = false
    private var timer: Timer?
    private let metrics = DockShelfMetrics()
    private let panel = GlassPanel(material: .popover, cornerRadius: 16)
    private let model = DockPreviewModel()

    private var candidatePID: pid_t?
    private var candidateSince = Date.distantPast
    private var shownPID: pid_t?
    private var lastInside = Date()
    private var lastAnchor: CGRect?

    private let hoverDelay: TimeInterval = 0.3
    private let hideGrace: TimeInterval = 0.28

    init() {
        model.metrics = metrics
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
        let nearEdge = NSScreen.screens.contains { screen in
            screen.frame.contains(mouse) && !screen.visibleFrame.insetBy(dx: 2, dy: 2).contains(mouse)
        }
        let app = nearEdge ? Dock.app(at: Screens.mouseAX) : nil

        if let app, app.activationPolicy == .regular {
            lastInside = Date()
            let pid = app.processIdentifier
            if pid == shownPID {
                // Same icon: follow the icon if the Dock moved (magnification, autohide).
                if let anchor = Dock.itemFrame(at: Screens.mouseAX) { lastAnchor = anchor }
                return
            }
            if candidatePID != pid { candidatePID = pid; candidateSince = Date(); return }
            if Date().timeIntervalSince(candidateSince) >= (shownPID == nil ? hoverDelay : 0) {
                show(app)
            }
        } else {
            candidatePID = nil
            if panel.isVisible, Date().timeIntervalSince(lastInside) > hideGrace { hide() }
        }
    }

    // MARK: Presentation

    private func show(_ app: NSRunningApplication) {
        let windows = Windows.of(pid: app.processIdentifier)
        guard !windows.isEmpty else { hide(); return }
        shownPID = app.processIdentifier
        model.load(app: app, windows: windows)
        present(anchor: Dock.itemFrame(at: Screens.mouseAX))
        captureThumbnails(visibleWindowIDs)
    }

    private func reload() {
        guard let pid = shownPID, let app = NSRunningApplication(processIdentifier: pid) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.shownPID == pid else { return }
            let windows = Windows.of(pid: pid)
            if windows.isEmpty { self.hide(); return }
            self.model.load(app: app, windows: windows)
            self.layout(anchor: Dock.itemFrame(at: Screens.mouseAX) ?? self.lastAnchor)
            self.captureThumbnails(self.visibleWindowIDs)
        }
    }

    /// Places the panel using the pure geometry in `DockShelfLayout` so the strip is always
    /// centred on the Dock icon and never clipped by a screen edge.
    private func present(anchor: CGRect?) {
        layout(anchor: anchor)
        panel.orderFrontRegardless()
        panel.displayIfNeeded()
    }

    private func layout(anchor: CGRect?) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        else { return }
        let anchorRect = anchor.map(Screens.cocoaRect(fromAX:))
            ?? CGRect(x: mouse.x - 22, y: mouse.y - 22, width: 44, height: 44)
        lastAnchor = anchor
        let geometry = DockShelfLayout.geometry(windowCount: model.windows.count,
                                                in: screen.visibleFrame,
                                                anchor: anchorRect,
                                                screen: screen.frame,
                                                metrics: metrics)
        model.apply(geometry)
        panel.setFrame(CGRect(origin: geometry.origin, size: geometry.size), display: true)
        panel.displayIfNeeded()
    }

    private var visibleWindowIDs: [CGWindowID] {
        model.visibleWindows.filter { !$0.isMinimized }.map(\.windowID)
    }

    private func captureThumbnails(_ windowIDs: [CGWindowID]) {
        model.showsHeaderButtons = AppSettings.shared.isActive(.dockPreviewQuickActions)
        guard AppSettings.shared.isActive(.dockPreviewThumbnails) else { model.thumbnails = [:]; return }
        let pid = shownPID
        WindowThumbnailer.capture(windowIDs: windowIDs, maxSize: model.thumbnailSize) { [weak self] images in
            guard let self, self.shownPID == pid else { return }
            self.model.thumbnails.merge(images) { $1 }
        }
    }

    private func hide() {
        panel.orderOut(nil)
        shownPID = nil
        candidatePID = nil
        model.thumbnails = [:]
        model.hoveredWindowID = nil
    }
}

final class DockPreviewModel: ObservableObject {
    @Published var appName = ""
    @Published var icon: NSImage?
    @Published var windows: [WindowRef] = []
    @Published var thumbnails: [CGWindowID: NSImage] = [:]
    @Published var showsHeaderButtons = true
    @Published var hoveredWindowID: CGWindowID?
    @Published var cardWidth: CGFloat = 220
    @Published var cardHeight: CGFloat = 138
    @Published var panelSize: CGSize = .zero
    @Published private(set) var visibleCount = 1

    private(set) weak var app: NSRunningApplication?
    var metrics = DockShelfMetrics()
    var onDismiss: () -> Void = {}
    var onChange: () -> Void = {}

    /// The window the traffic lights act on: the hovered card, else the frontmost window.
    var targetWindow: WindowRef? {
        if let id = hoveredWindowID, let hovered = windows.first(where: { $0.id == id }) { return hovered }
        return windows.first
    }

    var visibleWindows: [WindowRef] { Array(windows.prefix(visibleCount)) }

    var thumbnailSize: CGSize {
        CGSize(width: cardWidth * 2, height: cardHeight * 2)
    }

    func load(app: NSRunningApplication, windows: [WindowRef]) {
        self.app = app
        appName = app.localizedName ?? ""
        icon = app.icon
        self.windows = windows
        if let id = hoveredWindowID, !windows.contains(where: { $0.id == id }) { hoveredWindowID = nil }
    }

    func apply(_ geometry: DockShelfGeometry) {
        cardWidth = geometry.cardWidth
        cardHeight = geometry.cardHeight
        visibleCount = geometry.visibleWindowCount
        panelSize = geometry.size
    }
}
