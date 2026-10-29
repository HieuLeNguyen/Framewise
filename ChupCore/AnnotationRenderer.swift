import CoreGraphics
import CoreText
import Foundation

/// Vẽ tài liệu chú thích bằng Core Graphics. Dùng chung cho canvas và xuất file để hai bên khớp từng pixel.
/// Mọi hàm `draw…` nhận context đã đặt **gốc trên-trái theo toạ độ nguồn**.
public final class AnnotationRenderer: @unchecked Sendable {
    let lock = NSLock()
    /// Bộ đệm kết quả che thông tin (giữ tối đa `redactCacheLimit` mục, bỏ mục cũ nhất).
    var redactCache: [RedactKey: CGImage] = [:]
    var redactOrder: [RedactKey] = []
    let redactCacheLimit = 32
    /// Số lần thực sự chạy bộ lọc che; để test kiểm tra bộ đệm.
    var redactComputeCount = 0

    public init() {}

    /// Ảnh đầu ra đầy đủ: nền + vùng che + nét vẽ, rồi cắt/xoay/lật.
    public func render(_ doc: AnnotationDocument, base: CGImage) -> CGImage? {
        let t = doc.transform
        let w = Int(t.outputSize.width.rounded()), h = Int(t.outputSize.height.rounded())
        guard w > 0, h > 0, let ctx = Self.makeContext(width: w, height: h) else { return nil }
        Self.flipToTopLeft(ctx, height: CGFloat(h))
        ctx.concatenate(t.affine)
        draw(doc.annotations, base: base, canvasSize: doc.canvasSize, showTranslation: doc.showTranslation, in: ctx)
        return ctx.makeImage()
    }

    /// Nền + vùng che + các nét khác theo thứ tự. `showTranslation == false` bỏ qua mọi khối dịch.
    public func draw(_ annotations: [Annotation], base: CGImage, canvasSize: CGSize, showTranslation: Bool = true, in ctx: CGContext) {
        Self.drawImage(base, in: CGRect(origin: .zero, size: canvasSize), ctx: ctx)
        for a in annotations { if case .redact = a.kind { drawRedaction(a, base: base, canvasSize: canvasSize, in: ctx) } }
        for a in annotations {
            if case .translation = a.kind, !showTranslation { continue }
            draw(a, in: ctx)
        }
    }

    /// Một nét (không gồm vùng che, vùng che cần ảnh gốc).
    public func draw(_ a: Annotation, in ctx: CGContext) {
        let s = a.style
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(CGFloat(s.width))
        ctx.setStrokeColor(s.color.cgColor)
        ctx.setFillColor(s.color.cgColor)

        switch a.kind {
        case let .arrow(from, to):
            applyShadow(s, ctx)
            drawArrow(from: from, to: to, width: CGFloat(s.width), ctx: ctx)
        case let .line(from, to):
            applyShadow(s, ctx)
            ctx.move(to: from); ctx.addLine(to: to); ctx.strokePath()
        case let .rect(r):
            applyShadow(s, ctx)
            let path = CGPath(roundedRect: r.standardized, cornerWidth: min(CGFloat(s.cornerRadius), r.width / 2, r.height / 2),
                              cornerHeight: min(CGFloat(s.cornerRadius), r.width / 2, r.height / 2), transform: nil)
            ctx.addPath(path)
            s.filled ? ctx.fillPath() : ctx.strokePath()
        case let .ellipse(r):
            applyShadow(s, ctx)
            ctx.addEllipse(in: r.standardized)
            s.filled ? ctx.fillPath() : ctx.strokePath()
        case let .pen(ps):
            ctx.addPath(Self.smoothPath(ps)); ctx.strokePath()
        case let .highlight(ps):
            ctx.setBlendMode(.multiply)
            ctx.setStrokeColor(s.color.cgColor.copy(alpha: 0.4) ?? s.color.cgColor)
            ctx.setLineCap(.square)
            ctx.addPath(Self.smoothPath(ps)); ctx.strokePath()
        case let .text(origin, string):
            drawText(string, origin: origin, style: s, ctx: ctx)
        case let .counter(center, number):
            drawCounter(number, center: center, style: s, ctx: ctx)
        case let .translation(b):
            drawTranslation(b, ctx: ctx)
        case .redact, .unknown:
            break
        }
    }

    /// Thay bằng bản thật ở RedactionRenderer.swift.
    func drawRedaction(_ a: Annotation, base: CGImage, canvasSize: CGSize, in ctx: CGContext) {
        redact(a, base: base, canvasSize: canvasSize, in: ctx)
    }

    // MARK: - Hình

    private func applyShadow(_ s: AnnotationStyle, _ ctx: CGContext) {
        guard s.shadow else { return }
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 6, color: CGColor(gray: 0, alpha: 0.35))
    }

    private func drawArrow(from: CGPoint, to: CGPoint, width: CGFloat, ctx: CGContext) {
        let dx = to.x - from.x, dy = to.y - from.y
        let len = hypot(dx, dy)
        guard len > 0 else { return }
        let ux = dx / len, uy = dy / len
        let head = min(AnnotationGeometry.arrowHeadLength(width: Double(width)), len * 0.8)
        let half = head * 0.4
        let base = CGPoint(x: to.x - ux * head, y: to.y - uy * head)
        // Vẽ thân và đầu thành một hình để bóng đổ không bị chồng hai lần.
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.move(to: from)
        ctx.addLine(to: CGPoint(x: base.x + ux * head * 0.2, y: base.y + uy * head * 0.2))
        ctx.strokePath()
        ctx.move(to: to)
        ctx.addLine(to: CGPoint(x: base.x - uy * half, y: base.y + ux * half))
        ctx.addLine(to: CGPoint(x: base.x + uy * half, y: base.y - ux * half))
        ctx.closePath()
        ctx.fillPath()
        ctx.endTransparencyLayer()
    }

    /// Đường cong Catmull-Rom qua các điểm.
    static func smoothPath(_ ps: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = ps.first else { return path }
        path.move(to: first)
        guard ps.count > 2 else {
            path.addLine(to: ps.last ?? first)
            return path
        }
        for i in 0..<(ps.count - 1) {
            let p0 = ps[max(i - 1, 0)], p1 = ps[i], p2 = ps[i + 1], p3 = ps[min(i + 2, ps.count - 1)]
            path.addCurve(to: p2,
                          control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                          control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        return path
    }

    // MARK: - Chữ và số

    private func drawText(_ string: String, origin: CGPoint, style s: AnnotationStyle, ctx: CGContext) {
        let fontSize = CGFloat(s.fontSize)
        let size = TextLayout.size(of: string, fontSize: fontSize)
        let rect = CGRect(origin: origin, size: size)
        var textColor = s.color.cgColor
        switch s.textBackground {
        case .solid:
            let pad = fontSize * 0.25
            ctx.saveGState()
            applyShadow(s, ctx)
            ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: -pad, dy: -pad * 0.6), cornerWidth: pad, cornerHeight: pad, transform: nil))
            ctx.fillPath()
            ctx.restoreGState()
            textColor = Self.contrastingText(on: s.color)
        case .outline, .none:
            if s.textBackground == .none { applyShadow(s, ctx) }
        }
        let attr = NSMutableAttributedString(attributedString: TextLayout.attributed(string.isEmpty ? " " : string,
                                                                                     fontSize: fontSize, color: textColor))
        if s.textBackground == .outline {
            let all = NSRange(location: 0, length: attr.length)
            attr.addAttribute(NSAttributedString.Key(kCTStrokeColorAttributeName as String), value: CGColor(gray: 0, alpha: 1), range: all)
            attr.addAttribute(NSAttributedString.Key(kCTStrokeWidthAttributeName as String), value: -8.0, range: all)
        }
        drawAttributed(attr, in: rect, ctx: ctx)
    }

    private func drawCounter(_ number: Int, center: CGPoint, style s: AnnotationStyle, ctx: CGContext) {
        let d = AnnotationGeometry.counterDiameter(fontSize: s.fontSize)
        let circle = CGRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d)
        ctx.saveGState()
        applyShadow(s, ctx)
        ctx.fillEllipse(in: circle)
        ctx.restoreGState()
        let text = "\(number)"
        let size = TextLayout.size(of: text, fontSize: CGFloat(s.fontSize))
        let attr = TextLayout.attributed(text, fontSize: CGFloat(s.fontSize), color: Self.contrastingText(on: s.color))
        drawAttributed(attr, in: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                                        width: size.width, height: size.height), ctx: ctx)
    }

    /// Ô nền che chữ gốc + chữ dịch co vừa ô, căn trái, giữa theo chiều dọc.
    private func drawTranslation(_ b: TranslationBlock, ctx: CGContext) {
        let r = b.rect.standardized
        guard r.width > 0, r.height > 0 else { return }
        ctx.setFillColor(b.background.cgColor)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: min(2, r.width / 2), cornerHeight: min(2, r.height / 2), transform: nil))
        ctx.fillPath()
        let size = TextFit.fontSize(for: b.translated, in: r.size, lineHeight: CGFloat(b.lineHeight))
        let pad = TextFit.padding(for: size)
        let width = r.width - 2 * pad
        let measured = TextLayout.size(of: b.translated, fontSize: size, maxWidth: width)
        ctx.clip(to: r)
        drawAttributed(TextLayout.attributed(b.translated, fontSize: size, color: b.foreground.cgColor),
                       in: CGRect(x: r.minX + pad, y: r.midY - measured.height / 2, width: width, height: measured.height), ctx: ctx)
    }

    /// CoreText vẽ theo gốc dưới-trái: lật cục bộ trong khung chữ.
    private func drawAttributed(_ attr: NSAttributedString, in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textMatrix = .identity
        let setter = CTFramesetterCreateWithAttributedString(attr)
        let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0),
                                             CGPath(rect: CGRect(origin: .zero, size: CGSize(width: rect.width + 1, height: rect.height)), transform: nil), nil)
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
    }

    public static func contrastingText(on c: RGBA) -> CGColor {
        c.luminance > 0.6 ? CGColor(gray: 0, alpha: 1) : CGColor(gray: 1, alpha: 1)
    }

    // MARK: - Context

    static func makeContext(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// Đặt gốc trên-trái cho context bitmap.
    public static func flipToTopLeft(_ ctx: CGContext, height: CGFloat) {
        ctx.translateBy(x: 0, y: height)
        ctx.scaleBy(x: 1, y: -1)
    }

    /// Vẽ ảnh đúng chiều trong context gốc trên-trái.
    public static func drawImage(_ image: CGImage, in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }
}
