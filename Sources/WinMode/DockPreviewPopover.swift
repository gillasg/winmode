import AppKit
import SwiftUI
import WinModeCore

/// Content of the Dock hover shelf: a glass header with macOS traffic lights on the left,
/// and one preview card per window underneath. Nothing is drawn on top of the thumbnails.
struct DockPreviewPopover: View {
    @ObservedObject var model: DockPreviewModel

    private var metrics: DockShelfMetrics { model.metrics }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.headerSpacing) {
            header
            HStack(spacing: metrics.cardSpacing) {
                ForEach(model.visibleWindows) { window in
                    WindowPreviewCard(window: window,
                                      thumbnail: model.thumbnails[window.windowID],
                                      icon: model.icon,
                                      width: model.cardWidth,
                                      height: model.cardHeight,
                                      isTarget: model.targetWindow?.id == window.id,
                                      onActivate: { window.raise(); model.onDismiss() },
                                      onHover: { inside in
                                          if inside { model.hoveredWindowID = window.id }
                                      })
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(metrics.padding)
        .frame(width: model.panelSize.width, height: model.panelSize.height, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 8) {
            TrafficLights(isEnabled: model.showsHeaderButtons && model.targetWindow != nil,
                          onClose: closeTarget,
                          onMinimize: minimizeTarget,
                          onMaximize: maximizeTarget)
            if let icon = model.icon {
                Image(nsImage: icon).resizable().interpolation(.high)
                    .frame(width: 16, height: 16)
            }
            Text(model.appName).font(.headline).lineLimit(1)
            Spacer(minLength: 8)
            Text(windowCount).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(height: metrics.headerHeight)
    }

    private var windowCount: String {
        let total = model.windows.count
        if total > model.visibleCount { return "\(model.visibleCount) of \(total) windows" }
        return total == 1 ? "1 window" : "\(total) windows"
    }

    // MARK: Header actions

    private func closeTarget() {
        guard let window = model.targetWindow else { return }
        window.close()
        // Lets Auto-Quit finish the job when this was the app's last window.
        NotificationCenter.default.post(name: .winModeWindowDidClose, object: nil,
                                        userInfo: [Notification.Name.winModeWindowPIDKey: window.pid])
        model.onChange()
    }

    private func minimizeTarget() {
        model.targetWindow?.minimize()
        model.onChange()
    }

    private func maximizeTarget() {
        guard let window = model.targetWindow else { return }
        window.raise()
        if NSEvent.modifierFlags.contains(.option) {
            window.toggleFullScreen()
        } else {
            window.toggleMaximize()
        }
        model.onChange()
    }
}

/// The three traffic lights, drawn the way macOS draws window controls.
struct TrafficLights: View {
    let isEnabled: Bool
    let onClose: () -> Void
    let onMinimize: () -> Void
    let onMaximize: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            dot(.init(red: 1.0, green: 0.37, blue: 0.34), symbol: "xmark",
                help: "Close Window", action: onClose)
            dot(.init(red: 1.0, green: 0.74, blue: 0.20), symbol: "minus",
                help: "Minimize", action: onMinimize)
            dot(.init(red: 0.16, green: 0.78, blue: 0.25), symbol: "plus",
                help: "Maximize (Option-click for full screen)", action: onMaximize)
        }
        .opacity(isEnabled ? 1 : 0.35)
        .allowsHitTesting(isEnabled)
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.1)) { hovering = inside }
        }
    }

    private func dot(_ color: Color, symbol: String, help: String,
                     action: @escaping () -> Void) -> some View {
        ZStack {
            Circle()
                .fill(color)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5))
            if hovering {
                Image(systemName: symbol)
                    .font(.system(size: 7, weight: .heavy))
                    .foregroundStyle(Color.black.opacity(0.55))
            }
        }
        .frame(width: 12, height: 12)
        .contentShape(Circle())
        .onTapGesture(perform: action)
        .help(help)
    }
}

struct WindowPreviewCard: View {
    let window: WindowRef
    let thumbnail: NSImage?
    let icon: NSImage?
    let width: CGFloat
    let height: CGFloat
    let isTarget: Bool
    let onActivate: () -> Void
    let onHover: (Bool) -> Void

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            preview
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: borderWidth)
                )
            Text(window.title.isEmpty ? "Untitled" : window.title)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(window.isMinimized ? .secondary : .primary)
                .frame(width: width, height: 16, alignment: .leading)
        }
        .contentShape(Rectangle())
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.1)) { hovering = inside }
            onHover(inside)
        }
        .onTapGesture(perform: onActivate)
        .help(window.title)
    }

    private var borderColor: Color {
        if isTarget { return .accentColor }
        return hovering ? Color.primary.opacity(0.22) : Color.primary.opacity(0.09)
    }

    private var borderWidth: CGFloat { isTarget ? 1.5 : 0.5 }

    @ViewBuilder private var preview: some View {
        if let thumbnail {
            Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.08))
        } else {
            // Fallback when Screen Recording is not granted or the window is minimized.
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
