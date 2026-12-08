import AppKit
import SwiftUI
import WinModeCore

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var permissions: PermissionMonitor
    @State private var newExclusion = ""
    @State private var selectedExclusion: String?

    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                PermissionsCard(permissions: permissions)
            }

            Section {
                ForEach(FeatureFlag.allCases) { feature in
                    Toggle(isOn: Binding(get: { settings[feature] }, set: { settings[feature] = $0 })) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(feature.title)
                                Text(feature.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: feature.symbol).foregroundStyle(Color.accentColor)
                        }
                    }
                    .toggleStyle(.switch)
                    .padding(.leading, feature.parent == nil ? 0 : 22)
                    .disabled(feature.parent.map { !settings.isActive($0) } ?? false)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if settings.threeFingerTrackpadConflict {
                        Label {
                            Text("macOS is also using three-finger vertical swipes for Mission Control or App Exposé. Set both to four fingers in System Settings → Trackpad → More Gestures, otherwise both actions run on the same swipe.")
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill")
                        }
                        .foregroundStyle(.orange)
                    } else {
                        Text("Keep Mission Control and App Exposé on four fingers in System Settings → Trackpad → More Gestures so they do not share the three-finger swipe.")
                    }
                }
                .font(.caption)
            }

            Section {
                List(selection: $selectedExclusion) {
                    Text("Finder").foregroundStyle(.secondary)
                        .help("Finder is always excluded.")
                        .selectionDisabled()
                    ForEach(settings.autoQuitRules.userExclusions, id: \.self) { id in
                        Text(displayName(for: id)).tag(id)
                    }
                }
                .frame(minHeight: 90)
                HStack {
                    TextField("Bundle ID, e.g. com.spotify.client", text: $newExclusion)
                        .onSubmit(add)
                    Button("Add", action: add).disabled(newExclusion.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Add Running App…") { pickRunningApp() }
                    Button {
                        if let s = selectedExclusion { settings.removeExclusion(s); selectedExclusion = nil }
                    } label: { Image(systemName: "minus") }
                    .disabled(selectedExclusion == nil)
                }
            } header: {
                Text("Auto-Quit Exclusions")
            } footer: {
                Text("These apps keep running after their last window closes.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .disabled(!settings[.autoQuit])

            Section("General") {
                Toggle("Launch at Login", isOn: Binding(get: { settings.launchAtLogin },
                                                        set: { settings.launchAtLogin = $0 }))
                    .toggleStyle(.switch)
                HStack {
                    Text("Restore every feature and the exclusion list to their defaults.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset to Defaults…") { confirmReset = true }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(minWidth: 540, minHeight: 680)
        .confirmationDialog("Reset all WinMode settings to their defaults?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { settings.resetToDefaults() }
        }
    }

    private func add() {
        if settings.addExclusion(newExclusion) { newExclusion = "" }
    }

    private func displayName(for bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return "\(FileManager.default.displayName(atPath: url.path)) (\(bundleID))"
        }
        return bundleID
    }

    private func pickRunningApp() {
        let menu = NSMenu()
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.bundleIdentifier != nil {
            let item = NSMenuItem(title: app.localizedName ?? app.bundleIdentifier!, action: nil, keyEquivalent: "")
            item.image = app.icon.map { icon in
                let copy = icon.copy() as! NSImage
                copy.size = NSSize(width: 16, height: 16)
                return copy
            }
            item.representedObject = app.bundleIdentifier
            menu.addItem(item)
        }
        let handler = MenuHandler { settings.addExclusion($0) }
        menu.items.forEach { $0.target = handler; $0.action = #selector(MenuHandler.pick(_:)) }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        _ = handler // retained for the duration of the modal menu
    }
}

private final class MenuHandler: NSObject {
    let onPick: (String) -> Void
    init(_ onPick: @escaping (String) -> Void) { self.onPick = onPick }
    @objc func pick(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { onPick(id) }
    }
}

private struct PermissionsCard: View {
    @ObservedObject var permissions: PermissionMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Permissions", systemImage: "lock.shield").font(.headline)
                Spacer()
                Button {
                    permissions.refresh()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Check permission status again")
            }
            PermissionRow(title: "Accessibility",
                          detail: "Required to move, resize and observe windows and the Dock.",
                          granted: permissions.accessibilityGranted,
                          action: { permissions.openPane("Privacy_Accessibility") })
            Divider()
            PermissionRow(title: "Screen Recording",
                          detail: "Optional. Enables live window thumbnails; without it previews show app icons.",
                          granted: permissions.screenRecordingGranted,
                          action: { permissions.openPane("Privacy_ScreenCapture") })
        }
        .padding(.vertical, 4)
    }
}

private struct PermissionRow: View {
    let title: String
    let detail: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(granted ? .green : .orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Text("Granted")
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.green.opacity(0.15), in: Capsule())
                    .foregroundStyle(.green)
            } else {
                Button("Grant in System Settings", action: action)
                    .controlSize(.small)
            }
        }
    }
}
