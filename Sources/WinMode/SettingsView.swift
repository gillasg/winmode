import AppKit
import SwiftUI
import WinModeCore

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var permissions: PermissionMonitor
    @State private var newExclusion = ""
    @State private var selectedExclusion: String?

    var body: some View {
        Form {
            Section("Permissions") {
                PermissionRow(title: "Accessibility",
                              detail: "Required to move, resize and observe windows and the Dock.",
                              granted: permissions.accessibilityGranted,
                              action: permissions.requestAccessibility)
                PermissionRow(title: "Screen Recording",
                              detail: "Optional. Enables live window thumbnails; without it previews show app icons.",
                              granted: permissions.screenRecordingGranted,
                              action: permissions.requestScreenRecording)
            }

            Section("Features") {
                ForEach(Feature.allCases) { feature in
                    Toggle(isOn: Binding(get: { settings[feature] }, set: { settings[feature] = $0 })) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(feature.title)
                                Text(feature.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: feature.symbol)
                        }
                    }
                }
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

            Section("General") {
                Toggle("Launch at Login", isOn: Binding(get: { settings.launchAtLogin },
                                                        set: { settings.launchAtLogin = $0 }))
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 640)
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
                Text("Granted").foregroundStyle(.secondary)
            } else {
                Button("Open System Settings", action: action)
            }
        }
    }
}
