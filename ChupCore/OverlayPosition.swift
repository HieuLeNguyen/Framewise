import CoreGraphics

/// Vị trí hiển thị chồng thẻ ảnh vừa chụp. Toạ độ Cocoa (gốc dưới-trái).
public enum OverlayPosition: String, CaseIterable, Sendable {
    case topLeft, topCenter, topRight, bottomLeft, bottomCenter, bottomRight

    /// Ở mép dưới thì xoè cột lên trên, ở mép trên thì xoè xuống.
    public var expandsUpward: Bool { self == .bottomLeft || self == .bottomCenter || self == .bottomRight }
    public var isLeading: Bool { self == .topLeft || self == .bottomLeft }
    public var isTrailing: Bool { self == .topRight || self == .bottomRight }

    /// Khung kích thước `size` đặt theo vị trí trong `visible` (vùng không bị Dock/thanh menu che).
    public func frame(for size: CGSize, in visible: CGRect, margin: CGFloat = 16) -> CGRect {
        let x: CGFloat
        if isLeading { x = visible.minX + margin }
        else if isTrailing { x = visible.maxX - margin - size.width }
        else { x = visible.midX - size.width / 2 }
        let y = expandsUpward ? visible.minY + margin : visible.maxY - margin - size.height
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// Vị trí có tâm khung gần `center` nhất (dùng khi thả chồng thẻ sau khi kéo).
    public static func nearest(to center: CGPoint, size: CGSize, in visible: CGRect, margin: CGFloat = 16) -> OverlayPosition {
        allCases.min { a, b in
            let fa = a.frame(for: size, in: visible, margin: margin), fb = b.frame(for: size, in: visible, margin: margin)
            return hypot(fa.midX - center.x, fa.midY - center.y) < hypot(fb.midX - center.x, fb.midY - center.y)
        } ?? .bottomLeft
    }
}
