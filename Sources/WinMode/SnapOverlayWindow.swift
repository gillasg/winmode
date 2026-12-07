import AppKit

/// Translucent glass rectangle previewing where a window will snap.
final class SnapOverlayWindow {
    private let panel = GlassPanel(material: .hudWindow, cornerRadius: 12, interactive: false)

    init() {
        panel.level = .floating
        panel.effect.layer?.borderWidth = 1
        panel.effect.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.6).cgColor
        panel.alphaValue = 0
    }

    /// `axFrame` is in top-left-origin coordinates.
    func show(axFrame: CGRect) {
        let target = Screens.cocoaRect(fromAX: axFrame).insetBy(dx: 6, dy: 6)
        if !panel.isVisible {
            panel.setFrame(target, display: true)
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: { [panel] in panel.orderOut(nil) })
    }
}
