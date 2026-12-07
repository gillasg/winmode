import AppKit
import SwiftUI

/// Frosted-glass HUD listing individual windows for Option+Tab.
struct WindowSwitcherHUD: View {
    static let thumbSize = CGSize(width: 180, height: 112)
    @ObservedObject var model: SwitcherModel

    private var columns: [GridItem] {
        Array(repeating: GridItem(.fixed(Self.thumbSize.width + 12), spacing: 8),
              count: max(1, min(model.items.count, 6)))
    }

    var body: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                    cell(item, selected: index == model.selection)
                        .onTapGesture { model.onPick(index) }
                }
            }
            HStack(spacing: 14) {
                hint("⇥", "Next")
                hint("W", "Close")
                hint("M", "Minimize")
                hint("esc", "Cancel")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .fixedSize()
    }

    private func cell(_ item: SwitcherItem, selected: Bool) -> some View {
        VStack(spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let image = model.thumbnails[item.window.windowID] {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    } else if let icon = item.icon {
                        Image(nsImage: icon).resizable().frame(width: 56, height: 56)
                    }
                }
                .frame(width: Self.thumbSize.width, height: Self.thumbSize.height)
                .background(.quaternary.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                if let icon = item.icon, model.thumbnails[item.window.windowID] != nil {
                    Image(nsImage: icon).resizable().frame(width: 24, height: 24).offset(x: -4, y: 6)
                }
            }
            Text(item.window.title.isEmpty ? item.appName : item.window.title)
                .font(.callout)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: Self.thumbSize.width)
            Text(item.window.isMinimized ? "\(item.appName) — Minimized" : item.appName)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? Color.primary.opacity(0.12) : .clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2)
        )
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.caption.monospaced())
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
            Text(label)
        }
    }
}
