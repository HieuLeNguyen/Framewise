import CoreGraphics

/// Ánh xạ ảnh đầu ra (pixel, gốc trên-trái) ↔ view (điểm, gốc dưới-trái của AppKit).
public struct ViewportTransform: Equatable, Sendable {
    /// Số điểm màn hình trên một pixel ảnh.
    public var zoom: CGFloat
    /// Vị trí góc trên-trái của ảnh trong view.
    public var offset: CGPoint

    public init(zoom: CGFloat, offset: CGPoint) {
        self.zoom = zoom
        self.offset = offset
    }

    /// Vừa khít và nằm giữa view. `maxZoom` chặn phóng to ảnh nhỏ (thường = 1 / backingScaleFactor).
    public static func fit(image: CGSize, in view: CGSize, padding: CGFloat = 24, maxZoom: CGFloat) -> ViewportTransform {
        guard image.width > 0, image.height > 0 else { return ViewportTransform(zoom: 1, offset: .zero) }
        let zoom = min((view.width - 2 * padding) / image.width, (view.height - 2 * padding) / image.height, maxZoom)
        let z = max(zoom, 0.01)
        return ViewportTransform(zoom: z, offset: CGPoint(x: (view.width - image.width * z) / 2,
                                                          y: (view.height + image.height * z) / 2))
    }

    public func toView(_ p: CGPoint) -> CGPoint {
        CGPoint(x: offset.x + p.x * zoom, y: offset.y - p.y * zoom)
    }

    public func toImage(_ v: CGPoint) -> CGPoint {
        CGPoint(x: (v.x - offset.x) / zoom, y: (offset.y - v.y) / zoom)
    }

    /// Thu phóng mà điểm ảnh dưới `anchor` (toạ độ view) đứng yên.
    public func zoomed(by factor: CGFloat, around anchor: CGPoint, minZoom: CGFloat = 0.05, maxZoom: CGFloat = 16) -> ViewportTransform {
        let p = toImage(anchor)
        let z = min(max(zoom * factor, minZoom), maxZoom)
        return ViewportTransform(zoom: z, offset: CGPoint(x: anchor.x - p.x * z, y: anchor.y + p.y * z))
    }
}
