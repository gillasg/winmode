import AppKit
import SwiftUI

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
        for feature in Feature.allCases {
            let mi = NSMenuItem(title: feature.title, action: #selector(toggle(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = feature.rawValue
            mi.state = settings[feature] ? .on : .off
            mi.image = NSImage(systemSymbolName: feature.symbol, accessibilityDescription: nil)
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        let prefs = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        prefs.target = self
        menu.addItem(prefs)
        menu.addItem(NSMenuItem(title: "Quit WinMode", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func toggle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let f = Feature(rawValue: raw) else { return }
        settings[f].toggle()
    }

    @objc private func openSettings() { showSettings() }

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 600),
                                  styleMask: [.titled, .closable, .miniaturizable],
                                  backing: .buffered, defer: false)
            window.title = "WinMode Settings"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(settings: settings, permissions: permissions))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

enum Feature: String, CaseIterable, Identifiable {
    case autoQuit, dockClick, dockPreview, maximize, aeroSnap, switcher, gestures
    var id: String { rawValue }

    var title: String {
        switch self {
        case .autoQuit: "Quit Apps When Last Window Closes"
        case .dockClick: "Click Dock Icon to Minimize"
        case .dockPreview: "Dock Window Previews"
        case .maximize: "Green Button Maximizes"
        case .aeroSnap: "Window Snapping"
        case .switcher: "Option-Tab Window Switcher"
        case .gestures: "Three-Finger Show Desktop"
        }
    }

    var detail: String {
        switch self {
        case .autoQuit: "Closing an app's last window quits it, except apps on the exclude list."
        case .dockClick: "Clicking the active app's Dock icon hides it; click again to bring it back."
        case .dockPreview: "Hover a Dock icon to see every window of that app."
        case .maximize: "Fills the screen on the current desktop. Option-click for native full screen."
        case .aeroSnap: "Drag to edges or corners, or use Control-Option-Arrow and U, I, J, K."
        case .switcher: "Option-Tab shows individual windows. W closes, M minimizes."
        case .gestures: "Swipe down with three fingers to show the desktop, swipe up to bring windows back."
        }
    }

    var symbol: String {
        switch self {
        case .autoQuit: "xmark.app"
        case .dockClick: "dock.arrow.down.rectangle"
        case .dockPreview: "rectangle.on.rectangle"
        case .maximize: "arrow.up.left.and.arrow.down.right"
        case .aeroSnap: "rectangle.split.2x1"
        case .switcher: "square.stack.3d.forward.dottedline"
        case .gestures: "hand.draw"
        }
    }
}

extension AppSettings {
    subscript(feature: Feature) -> Bool {
        get {
            switch feature {
            case .autoQuit: autoQuitEnabled
            case .dockClick: dockClickEnabled
            case .dockPreview: dockPreviewEnabled
            case .maximize: maximizeEnabled
            case .aeroSnap: aeroSnapEnabled
            case .switcher: switcherEnabled
            case .gestures: gesturesEnabled
            }
        }
        set {
            switch feature {
            case .autoQuit: autoQuitEnabled = newValue
            case .dockClick: dockClickEnabled = newValue
            case .dockPreview: dockPreviewEnabled = newValue
            case .maximize: maximizeEnabled = newValue
            case .aeroSnap: aeroSnapEnabled = newValue
            case .switcher: switcherEnabled = newValue
            case .gestures: gesturesEnabled = newValue
            }
        }
    }
}
