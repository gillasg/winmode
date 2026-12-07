import CoreGraphics

/// A snap target. Geometry uses top-left-origin coordinates (Accessibility space),
/// so "top" means the smallest y.
public enum SnapZone: String, CaseIterable, Sendable {
    case leftHalf, rightHalf, maximize
    case topLeft, topRight, bottomLeft, bottomRight
}

public enum SnapGeometry {
    /// Which zone (if any) the cursor is in while dragging a window.
    /// - Parameters:
    ///   - point: cursor position, top-left-origin.
    ///   - screen: full frame of the screen under the cursor, top-left-origin.
    ///   - edge: distance from an edge that activates a zone.
    ///   - corner: size of the corner hot-zone along each edge.
    public static func zone(at point: CGPoint, in screen: CGRect,
                            edge: CGFloat = 6, corner: CGFloat = 80) -> SnapZone? {
        guard screen.insetBy(dx: -1, dy: -1).contains(point) else { return nil }
        let nearLeft = point.x <= screen.minX + edge
        let nearRight = point.x >= screen.maxX - edge
        let nearTop = point.y <= screen.minY + edge
        let nearBottom = point.y >= screen.maxY - edge
        let inTopBand = point.y <= screen.minY + corner
        let inBottomBand = point.y >= screen.maxY - corner
        let inLeftBand = point.x <= screen.minX + corner
        let inRightBand = point.x >= screen.maxX - corner

        if (nearLeft && inTopBand) || (nearTop && inLeftBand) { return .topLeft }
        if (nearRight && inTopBand) || (nearTop && inRightBand) { return .topRight }
        if (nearLeft && inBottomBand) || (nearBottom && inLeftBand) { return .bottomLeft }
        if (nearRight && inBottomBand) || (nearBottom && inRightBand) { return .bottomRight }
        if nearLeft { return .leftHalf }
        if nearRight { return .rightHalf }
        if nearTop { return .maximize }
        return nil
    }

    /// Target frame for a zone inside the usable (visible) screen frame.
    public static func frame(for zone: SnapZone, in visible: CGRect) -> CGRect {
        let halfW = (visible.width / 2).rounded(.down)
        let halfH = (visible.height / 2).rounded(.down)
        let rightW = visible.width - halfW
        let bottomH = visible.height - halfH
        switch zone {
        case .maximize:
            return visible
        case .leftHalf:
            return CGRect(x: visible.minX, y: visible.minY, width: halfW, height: visible.height)
        case .rightHalf:
            return CGRect(x: visible.minX + halfW, y: visible.minY, width: rightW, height: visible.height)
        case .topLeft:
            return CGRect(x: visible.minX, y: visible.minY, width: halfW, height: halfH)
        case .topRight:
            return CGRect(x: visible.minX + halfW, y: visible.minY, width: rightW, height: halfH)
        case .bottomLeft:
            return CGRect(x: visible.minX, y: visible.minY + halfH, width: halfW, height: bottomH)
        case .bottomRight:
            return CGRect(x: visible.minX + halfW, y: visible.minY + halfH, width: rightW, height: bottomH)
        }
    }

    /// Converts a rect between bottom-left-origin (Cocoa) and top-left-origin (Accessibility)
    /// space. The transform is its own inverse. `primaryHeight` is the height of the
    /// screen that owns the menu bar.
    public static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public static func flip(_ point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}
