import CoreGraphics

/// Biến đổi toạ độ nguồn (ảnh gốc) ↔ đầu ra (ảnh sau cắt → xoay → lật). Cả hai gốc trên-trái.
public struct DocumentTransform: Sendable {
    public let outputSize: CGSize
    /// Ma trận nguồn → đầu ra, dùng trực tiếp cho CGContext gốc trên-trái.
    public let affine: CGAffineTransform
    private let inverse: CGAffineTransform

    public init(canvasSize: CGSize, crop: CGRect?, rotation: Rotation, flipH: Bool, flipV: Bool) {
        let c = crop ?? CGRect(origin: .zero, size: canvasSize)
        var t = CGAffineTransform(translationX: -c.minX, y: -c.minY)
        let w = c.width, h = c.height
        // x' = a·x + c·y + tx, y' = b·x + d·y + ty
        switch rotation {
        case .r0: break
        case .r90: t = t.concatenating(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0))
        case .r180: t = t.concatenating(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h))
        case .r270: t = t.concatenating(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w))
        }
        let size = (rotation == .r90 || rotation == .r270) ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
        if flipH { t = t.concatenating(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: size.width, ty: 0)) }
        if flipV { t = t.concatenating(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: size.height)) }
        outputSize = size
        affine = t
        inverse = t.inverted()
    }

    public func toOutput(_ p: CGPoint) -> CGPoint { p.applying(affine) }
    public func toSource(_ p: CGPoint) -> CGPoint { p.applying(inverse) }
}
