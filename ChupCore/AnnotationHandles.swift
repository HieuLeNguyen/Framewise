import CoreGraphics

public enum Handle: Hashable, Sendable, CaseIterable {
    case start, end                                                    // mũi tên, đường thẳng
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left   // khung, elip, vùng che
}

extension AnnotationGeometry {
    /// Tay nắm theo toạ độ nguồn. Bút, chữ, số chỉ di chuyển nên không có tay nắm.
    public static func handles(of a: Annotation) -> [Handle: CGPoint] {
        switch a.kind {
        case let .arrow(from, to), let .line(from, to):
            return [.start: from, .end: to]
        case let .rect(r), let .ellipse(r), let .redact(r):
            return frameHandles(r.standardized)
        case let .translation(b):
            return frameHandles(b.rect.standardized)
        default:
            return [:]
        }
    }

    private static func frameHandles(_ r: CGRect) -> [Handle: CGPoint] {
        [.topLeft: CGPoint(x: r.minX, y: r.minY), .top: CGPoint(x: r.midX, y: r.minY),
                    .topRight: CGPoint(x: r.maxX, y: r.minY), .right: CGPoint(x: r.maxX, y: r.midY),
                    .bottomRight: CGPoint(x: r.maxX, y: r.maxY), .bottom: CGPoint(x: r.midX, y: r.maxY),
                    .bottomLeft: CGPoint(x: r.minX, y: r.maxY), .left: CGPoint(x: r.minX, y: r.midY)]
    }

    /// Kéo một tay nắm tới `p`. `constrain` (giữ ⇧): góc 45° cho đoạn thẳng, giữ tỉ lệ cho góc khung.
    public static func resizing(_ a: Annotation, handle: Handle, to p: CGPoint, constrain: Bool) -> Annotation {
        var out = a
        switch a.kind {
        case let .arrow(from, to):
            out.kind = handle == .start ? .arrow(from: constrain ? snap45(from: to, to: p) : p, to: to)
                                        : .arrow(from: from, to: constrain ? snap45(from: from, to: p) : p)
        case let .line(from, to):
            out.kind = handle == .start ? .line(from: constrain ? snap45(from: to, to: p) : p, to: to)
                                        : .line(from: from, to: constrain ? snap45(from: from, to: p) : p)
        case let .rect(r): out.kind = .rect(resized(r, handle, p, constrain))
        case let .ellipse(r): out.kind = .ellipse(resized(r, handle, p, constrain))
        case let .redact(r): out.kind = .redact(resized(r, handle, p, constrain))
        case var .translation(b): b.rect = resized(b.rect, handle, p, constrain); out.kind = .translation(b)
        default: break
        }
        return out
    }

    private static func resized(_ r: CGRect, _ h: Handle, _ p: CGPoint, _ constrain: Bool) -> CGRect {
        let r = r.standardized
        var minX = r.minX, minY = r.minY, maxX = r.maxX, maxY = r.maxY
        switch h {
        case .topLeft: minX = p.x; minY = p.y
        case .top: minY = p.y
        case .topRight: maxX = p.x; minY = p.y
        case .right: maxX = p.x
        case .bottomRight: maxX = p.x; maxY = p.y
        case .bottom: maxY = p.y
        case .bottomLeft: minX = p.x; maxY = p.y
        case .left: minX = p.x
        case .start, .end: return r
        }
        let isCorner = [.topLeft, .topRight, .bottomRight, .bottomLeft].contains(h)
        guard constrain, isCorner, r.width > 0, r.height > 0 else {
            return CGRect(from: CGPoint(x: minX, y: minY), to: CGPoint(x: maxX, y: maxY))
        }
        // Giữ tỉ lệ: neo ở góc đối diện, lấy cạnh dài hơn theo tỉ lệ ban đầu.
        let anchor: CGPoint
        switch h {
        case .topLeft: anchor = CGPoint(x: r.maxX, y: r.maxY)
        case .topRight: anchor = CGPoint(x: r.minX, y: r.maxY)
        case .bottomLeft: anchor = CGPoint(x: r.maxX, y: r.minY)
        default: anchor = CGPoint(x: r.minX, y: r.minY)
        }
        let aspect = r.width / r.height
        var w = abs(p.x - anchor.x), hgt = abs(p.y - anchor.y)
        if hgt == 0 || w / hgt > aspect { hgt = w / aspect } else { w = hgt * aspect }
        let corner = CGPoint(x: anchor.x + (p.x >= anchor.x ? w : -w), y: anchor.y + (p.y >= anchor.y ? hgt : -hgt))
        return CGRect(from: anchor, to: corner)
    }

    public static func moved(_ a: Annotation, by d: CGVector) -> Annotation {
        func m(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + d.dx, y: p.y + d.dy) }
        var out = a
        switch a.kind {
        case let .arrow(from, to): out.kind = .arrow(from: m(from), to: m(to))
        case let .line(from, to): out.kind = .line(from: m(from), to: m(to))
        case let .rect(r): out.kind = .rect(r.offsetBy(dx: d.dx, dy: d.dy))
        case let .ellipse(r): out.kind = .ellipse(r.offsetBy(dx: d.dx, dy: d.dy))
        case let .redact(r): out.kind = .redact(r.offsetBy(dx: d.dx, dy: d.dy))
        case let .pen(ps): out.kind = .pen(ps.map(m))
        case let .highlight(ps): out.kind = .highlight(ps.map(m))
        case let .text(origin, s): out.kind = .text(origin: m(origin), string: s)
        case let .counter(c, n): out.kind = .counter(center: m(c), number: n)
        case var .translation(b): b.rect = b.rect.offsetBy(dx: d.dx, dy: d.dy); out.kind = .translation(b)
        case .unknown: break
        }
        return out
    }

    /// Giữ độ dài, làm tròn góc về bội số 45°.
    public static func snap45(from a: CGPoint, to b: CGPoint) -> CGPoint {
        let dx = b.x - a.x, dy = b.y - a.y
        let len = hypot(dx, dy)
        let step = CGFloat.pi / 4
        let angle = (atan2(dy, dx) / step).rounded() * step
        return CGPoint(x: a.x + len * cos(angle), y: a.y + len * sin(angle))
    }

    /// Hình vuông theo hướng kéo, cạnh bằng chiều dài hơn.
    public static func square(from a: CGPoint, to b: CGPoint) -> CGRect {
        let side = max(abs(b.x - a.x), abs(b.y - a.y))
        return CGRect(from: a, to: CGPoint(x: a.x + (b.x >= a.x ? side : -side), y: a.y + (b.y >= a.y ? side : -side)))
    }

    /// Đánh lại số thứ tự 1…n theo thứ tự trong mảng.
    public static func renumbered(_ annotations: [Annotation]) -> [Annotation] {
        var n = 0
        return annotations.map { a in
            guard case let .counter(center, _) = a.kind else { return a }
            n += 1
            var out = a
            out.kind = .counter(center: center, number: n)
            return out
        }
    }
}
