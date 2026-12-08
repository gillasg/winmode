import AppKit
import SwiftUI
import WinModeCore

/// SF Symbol status item, quick toggles and the Settings window.
final class MenuBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let settings: AppSettings
    private let permissions: PermissionMonitor
    private var settingsWindow: NSWindow?

    init(settings: AppSettings, permissions: PermissionMonitor) {
        self.settings = settings
        self.permissions = permissions
        super.init()
        item.button?.image = NSImage(systemSymbolName: "macwindow.on.rectangle",
                                     accessibilityDescription: "WinMode")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        permissions.refresh()
        if !permissions.accessibilityGranted {
            let warn = NSMenuItem(title: "Accessibility Access Needed…", action: #selector(openSettings), keyEquivalent: "")
            warn.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
            warn.target = self
            menu.addItem(warn)
            menu.addItem(.separator())
        }
        let enabled = FeatureFlag.allCases.filter { settings.isActive($0) }.count
        let status = NSMenuItem(title: "WinMode — \(enabled) of \(FeatureFlag.allCases.count) features on",
                                action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())
        for feature in FeatureFlag.allCases {
            let mi = NSMenuItem(title: feature.title, action: #selector(toggle(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = feature.rawValue
            mi.state = settings[feature] ? .on : .off
            mi.image = NSImage(systemSymbolName: feature.symbol, accessibilityDescription: nil)
            if let parent = feature.parent {
                mi.indentationLevel = 1
                mi.isEnabled = settings.isActive(parent)
            }
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        let prefs = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        prefs.target = self
        menu.addItem(prefs)
        menu.addItem(NSMenuItem(title: "Quit WinMode", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func toggle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let f = FeatureFlag(rawValue: raw) else { return }
        settings[f].toggle()
    }

    @objc private func openSettings() { showSettings() }

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 680),
                                  styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "WinMode Settings"
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.collectionBehavior.insert(.moveToActiveSpace)
            let glass = NSVisualEffectView()
            glass.material = .underWindowBackground
            glass.blendingMode = .behindWindow
            glass.state = .followsWindowActiveState
            let host = NSHostingView(rootView: SettingsView(settings: settings, permissions: permissions))
            host.translatesAutoresizingMaskIntoConstraints = false
            glass.addSubview(host)
            NSLayoutConstraint.activate([
                host.leadingAnchor.constraint(equalTo: glass.leadingAnchor),
                host.trailingAnchor.constraint(equalTo: glass.trailingAnchor),
                host.topAnchor.constraint(equalTo: glass.topAnchor),
                host.bottomAnchor.constraint(equalTo: glass.bottomAnchor)
            ])
            window.contentView = glass
            window.center()
            settingsWindow = window
        }
        permissions.refresh()
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

extension FeatureFlag {
    var title: String {
        switch self {
        case .autoQuit: "Quit Apps When Last Window Closes"
        case .dockClick: "Click Dock Icon to Minimize"
        case .dockPreview: "Dock Window Previews"
        case .dockPreviewThumbnails: "Live Thumbnails"
        case .dockPreviewQuickActions: "Hover Buttons on Previews"
        case .maximize: "Green Button Maximizes"
        case .aeroSnap: "Drag to Snap"
        case .keyboardSnap: "Keyboard Snapping"
        case .switcher: "Option-Tab Window Switcher"
        case .gestures: "Three-Finger Show Desktop"
        }
    }

    var detail: String {
        switch self {
        case .autoQuit: "Closing an app's last window quits it, except apps on the exclude list."
        case .dockClick: "Clicking the active app's Dock icon hides it; click again to bring it back."
        case .dockPreview: "Hover a Dock icon to see every window of that app."
        case .dockPreviewThumbnails: "Show live window images in previews (needs Screen Recording)."
        case .dockPreviewQuickActions: "Minimize, maximize and close buttons when hovering a preview."
        case .maximize: "Fills the screen on the current desktop. Option-click for native full screen."
        case .aeroSnap: "Drag a window to a screen edge or corner to snap it there."
        case .keyboardSnap: "Control-Option-Arrow for halves and maximize, U, I, J, K for quarters."
        case .switcher: "Option-Tab shows individual windows. W closes, M minimizes."
        case .gestures: "Swipe down with three fingers to show the desktop, swipe up to bring windows back."
        }
    }

    var symbol: String {
        switch self {
        case .autoQuit: "xmark.app"
        case .dockClick: "dock.arrow.down.rectangle"
        case .dockPreview: "rectangle.on.rectangle"
        case .dockPreviewThumbnails: "photo.on.rectangle"
        case .dockPreviewQuickActions: "xmark.circle"
        case .maximize: "arrow.up.left.and.arrow.down.right"
        case .aeroSnap: "rectangle.split.2x1"
        case .keyboardSnap: "keyboard"
        case .switcher: "square.stack.3d.forward.dottedline"
        case .gestures: "hand.draw"
        }
    }
}
