import AppKit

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
