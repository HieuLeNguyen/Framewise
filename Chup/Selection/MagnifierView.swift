import AppKit

/// Kính lúp: phóng to 15×15 pixel quanh con trỏ, kèm toạ độ pixel.
/// Là view nhỏ riêng nên di chuột chỉ vẽ lại ô này, không vẽ lại cả màn hình.
final class MagnifierView: NSView {
    static let zoom: CGFloat = 8
    static let pixelsAcross = 15                 // lẻ để có pixel giữa
    static var side: CGFloat { CGFloat(pixelsAcross) * zoom }
    static let labelHeight: CGFloat = 22
    static var viewSize: CGSize { CGSize(width: side, height: side + labelHeight) }

    /// Ảnh mẫu, vùng mẫu (pixel, gốc trên-trái) và pixel đang trỏ.
    private var image: CGImage?
    private var sampleRect: CGRect = .zero
    private var pixel: (x: Int, y: Int) = (0, 0)

    init() {
        super.init(frame: CGRect(origin: .zero, size: Self.viewSize))
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("không dùng") }

    /// Vùng 15×15 quanh pixel, dịch vào trong nếu sát mép để luôn đủ kích thước.
    static func sampleRect(around px: Int, _ py: Int, in pixelSize: CGSize) -> CGRect {
        let n = pixelsAcross
        let x = min(max(0, px - n / 2), max(0, Int(pixelSize.width) - n))
        let y = min(max(0, py - n / 2), max(0, Int(pixelSize.height) - n))
        return CGRect(x: x, y: y, width: n, height: n)
    }

    func update(pixel: (x: Int, y: Int), image: CGImage?, sampleRect: CGRect) {
        self.pixel = pixel
        if let image {
            self.image = image
            self.sampleRect = sampleRect
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let side = Self.side, zoom = Self.zoom
        let box = CGRect(x: 0, y: Self.labelHeight, width: side, height: side)
        let rounded = NSBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)

        ctx.saveGState()
        rounded.addClip()
        NSColor.black.setFill()
        box.fill()
        if let image {
            ctx.interpolationQuality = .none
            ctx.draw(image, in: CGRect(x: box.minX, y: box.maxY - CGFloat(image.height) * zoom,
                                       width: CGFloat(image.width) * zoom, height: CGFloat(image.height) * zoom))
        }
        ctx.restoreGState()

        // Ô pixel đang trỏ (đúng vị trí cả khi vùng mẫu bị dịch vì sát mép)
        let cx = CGFloat(pixel.x) - sampleRect.minX
        let cy = CGFloat(pixel.y) - sampleRect.minY
        let cell = CGRect(x: box.minX + cx * zoom, y: box.maxY - (cy + 1) * zoom, width: zoom, height: zoom)
        NSColor.white.setStroke()
        NSBezierPath(rect: cell).stroke()
        rounded.lineWidth = 2
        rounded.stroke()

        Label.draw("\(pixel.x), \(pixel.y)", at: CGPoint(x: box.midX, y: 0), centered: true)
    }
}

/// Nhãn chữ trắng trên nền đen mờ.
@MainActor
enum Label {
    static let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.white,
    ]

    static func size(of text: String) -> CGSize {
        let s = NSAttributedString(string: text, attributes: attributes).size()
        return CGSize(width: ceil(s.width) + 12, height: ceil(s.height) + 4)
    }

    static func draw(_ text: String, at point: CGPoint, centered: Bool = false) {
        let size = size(of: text)
        let bg = CGRect(x: centered ? point.x - size.width / 2 : point.x, y: point.y, width: size.width, height: size.height)
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 4, yRadius: 4).fill()
        NSAttributedString(string: text, attributes: attributes).draw(at: CGPoint(x: bg.minX + 6, y: bg.minY + 2))
    }
}

/// Nhãn kích thước vùng chọn.
final class SizeLabelView: NSView {
    var text = "" {
        didSet {
            setFrameSize(Label.size(of: text))
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) { Label.draw(text, at: .zero) }
}
