import AppKit
import SwiftUI

/// Content of the Dock hover popover: one card per window.
struct DockPreviewPopover: View {
    static let thumbSize = CGSize(width: 220, height: 138)
    @ObservedObject var model: DockPreviewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let icon = model.icon {
                    Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                }
                Text(model.appName).font(.headline)
                Spacer(minLength: 12)
                Button {
                    model.app?.terminate()
                    model.onDismiss()
                } label: {
                    Image(systemName: "power")
                }
                .buttonStyle(.borderless)
                .help("Quit \(model.appName)")
            }
            HStack(spacing: 10) {
                ForEach(model.windows) { window in
                    WindowPreviewCard(window: window,
                                      thumbnail: model.thumbnails[window.windowID],
                                      icon: model.icon,
                                      showsQuickActions: model.showsQuickActions,
                                      onActivate: { window.raise(); model.onDismiss() },
                                      onChange: model.onChange)
                }
            }
        }
        .padding(12)
        .fixedSize()
    }
}

struct WindowPreviewCard: View {
    let window: WindowRef
    let thumbnail: NSImage?
    let icon: NSImage?
    let showsQuickActions: Bool
    let onActivate: () -> Void
    let onChange: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                preview
                    .frame(width: DockPreviewPopover.thumbSize.width, height: DockPreviewPopover.thumbSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(hovering ? Color.accentColor : Color.primary.opacity(0.1),
                                          lineWidth: hovering ? 2 : 0.5)
                    )
                if hovering && showsQuickActions {
                    HStack(spacing: 4) {
                        QuickAction(symbol: "minus", help: "Minimize") { window.minimize(); onChange() }
                        QuickAction(symbol: "arrow.up.left.and.arrow.down.right", help: "Maximize") {
                            window.raise(); window.toggleMaximize(); onChange()
                        }
                        QuickAction(symbol: "xmark", help: "Close Window") { window.close(); onChange() }
                    }
                    .padding(6)
                    .transition(.opacity)
                }
            }
            Text(window.title.isEmpty ? "Untitled" : window.title)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(window.isMinimized ? .secondary : .primary)
                .frame(maxWidth: DockPreviewPopover.thumbSize.width)
        }
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
        .onTapGesture(perform: onActivate)
    }

    @ViewBuilder private var preview: some View {
        if let thumbnail {
            Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.08))
        } else {
            // Fallback card when Screen Recording is not granted or the window is minimized.
            VStack(spacing: 8) {
                if let icon { Image(nsImage: icon).resizable().frame(width: 48, height: 48) }
                if window.isMinimized {
                    Label("Minimized", systemImage: "dock.arrow.down.rectangle")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.quaternary.opacity(0.5))
        }
    }
}

/// Small circular glass button used on hover.
struct QuickAction: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 20, height: 20)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
