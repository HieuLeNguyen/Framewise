import CoreGraphics
import Foundation

/// Hình học của nét vẽ ở toạ độ nguồn: khung bao, hit-test, tay nắm, ràng buộc khi giữ ⇧.
public enum AnnotationGeometry {
    /// Đầu mũi tên dài bao nhiêu pixel theo độ dày nét.
    public static func arrowHeadLength(width: Double) -> CGFloat { CGFloat(max(width * 4, 16)) }
    /// Đường kính hình tròn số thứ tự.
    public static func counterDiameter(fontSize: Double) -> CGFloat { CGFloat(fontSize * 1.6) }

    // MARK: - Khung bao

    public static func bounds(of a: Annotation) -> CGRect {
        let half = CGFloat(a.style.width) / 2
        switch a.kind {
        case let .arrow(from, to):
            return CGRect(from: from, to: to).insetBy(dx: -arrowHeadLength(width: a.style.width) / 2,
                                                       dy: -arrowHeadLength(width: a.style.width) / 2)
        case let .line(from, to):
            return CGRect(from: from, to: to).insetBy(dx: -half, dy: -half)
        case let .rect(r), let .ellipse(r):
            return r.standardized.insetBy(dx: -half, dy: -half)
        case let .pen(ps), let .highlight(ps):
            return pointsBounds(ps).insetBy(dx: -half, dy: -half)
        case let .text(origin, string):
            return CGRect(origin: origin, size: TextLayout.size(of: string, fontSize: a.style.fontSize))
        case let .counter(center, _):
            let d = counterDiameter(fontSize: a.style.fontSize)
            return CGRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d)
        case let .redact(r):
            return r.standardized
        case let .translation(b):
            return b.rect.standardized
        case .unknown:
            return .null
        }
    }

    // MARK: - Hit-test

    /// Nét trên cùng (cuối mảng) trúng điểm. `scale` = số pixel nguồn trên một điểm màn hình.
    public static func hitTest(_ p: CGPoint, in annotations: [Annotation], scale: CGFloat = 1) -> UUID? {
        annotations.last(where: { hits(p, $0, scale: scale) })?.id
    }

    static func tolerance(width: Double, scale: CGFloat) -> CGFloat {
        max(6 * scale, CGFloat(width) / 2 + 3 * scale)
    }

    static func hits(_ p: CGPoint, _ a: Annotation, scale: CGFloat) -> Bool {
        let tol = tolerance(width: a.style.width, scale: scale)
        switch a.kind {
        case let .arrow(from, to), let .line(from, to):
            return distance(from: p, toSegment: from, to) <= tol
        case let .rect(r):
            let r = r.standardized
            guard r.insetBy(dx: -tol, dy: -tol).contains(p) else { return false }
            return a.style.filled || !r.insetBy(dx: tol, dy: tol).contains(p)
        case let .ellipse(r):
            let r = r.standardized
            let rx = r.width / 2, ry = r.height / 2
            guard rx > 0, ry > 0 else { return distance(from: p, toSegment: CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY)) <= tol }
            let dx = (p.x - r.midX) / rx, dy = (p.y - r.midY) / ry
            let d = (dx * dx + dy * dy).squareRoot()
            return a.style.filled ? d <= 1 + tol / min(rx, ry) : abs(d - 1) <= tol / min(rx, ry)
        case let .pen(ps), let .highlight(ps):
            if ps.count == 1 { return hypot(p.x - ps[0].x, p.y - ps[0].y) <= tol }
            return zip(ps, ps.dropFirst()).contains { distance(from: p, toSegment: $0, $1) <= tol }
        case .text:
            return bounds(of: a).insetBy(dx: -4 * scale, dy: -4 * scale).contains(p)
        case let .counter(center, _):
            return hypot(p.x - center.x, p.y - center.y) <= counterDiameter(fontSize: a.style.fontSize) / 2 + 2 * scale
        case let .redact(r):
            return r.standardized.contains(p)
        case let .translation(b):
            return b.rect.standardized.contains(p)
        case .unknown:
            return false
        }
    }

    static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        guard len2 > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    private static func pointsBounds(_ ps: [CGPoint]) -> CGRect {
        guard let first = ps.first else { return .null }
        return ps.dropFirst().reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
    }
}

extension CGRect {
    /// Khung chuẩn hoá từ hai điểm bất kỳ.
    init(from a: CGPoint, to b: CGPoint) {
        self.init(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
}
