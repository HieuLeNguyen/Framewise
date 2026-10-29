import AppKit

/// Kính lúp phóng to vùng pixel quanh con trỏ, kèm toạ độ pixel.
enum Magnifier {
    static let zoom: CGFloat = 8
    static let pixelsAcross = 15                 // số pixel hiển thị mỗi chiều (lẻ để có pixel giữa)
    static var side: CGFloat { CGFloat(pixelsAcross) * zoom }

    /// - Parameters:
    ///   - point: vị trí con trỏ trong toạ độ của view (gốc dưới-trái, theo điểm)
    ///   - bounds: khung của view, để đặt kính lúp không tràn khỏi màn hình
    static func draw(image: CGImage, scale: CGFloat, at point: CGPoint, in bounds: CGRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let px = Int((point.x * scale).rounded(.down))
        let py = Int(((bounds.height - point.y) * scale).rounded(.down))
        let half = pixelsAcross / 2
        let sample = CGRect(x: px - half, y: py - half, width: pixelsAcross, height: pixelsAcross)
        guard let crop = image.cropping(to: sample) else { return }

        // Đặt kính lúp ở góc dưới-phải con trỏ, lật sang phía kia khi sát mép.
        let labelHeight: CGFloat = 20
        var origin = CGPoint(x: point.x + 20, y: point.y - 20 - side - labelHeight)
        if origin.x + side > bounds.maxX { origin.x = point.x - 20 - side }
        if origin.y < bounds.minY { origin.y = point.y + 20 }
        let box = CGRect(origin: CGPoint(x: origin.x, y: origin.y + labelHeight), size: CGSize(width: side, height: side))

        ctx.saveGState()
        let clip = NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6)
        clip.addClip()
        ctx.interpolationQuality = .none
        // Vùng cắt có thể nhỏ hơn 15×15 khi sát mép ảnh: vẽ đúng tỉ lệ để pixel giữa vẫn nằm giữa.
        let drawRect = CGRect(x: box.minX + CGFloat(max(0, half - px)) * zoom,
                              y: box.maxY - CGFloat(max(0, half - py) + crop.height) * zoom,
                              width: CGFloat(crop.width) * zoom, height: CGFloat(crop.height) * zoom)
        NSColor.black.setFill()
        box.fill()
        ctx.draw(crop, in: drawRect)
        ctx.restoreGState()

        // Ô pixel giữa
        NSColor.white.setStroke()
        let center = NSBezierPath(rect: CGRect(x: box.midX - zoom / 2, y: box.midY - zoom / 2, width: zoom, height: zoom))
        center.lineWidth = 1
        center.stroke()
        let border = NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6)
        border.lineWidth = 2
        border.stroke()

        Label.draw("\(px), \(py)", at: CGPoint(x: box.midX, y: origin.y), centered: true)
    }
}

/// Nhãn chữ trắng trên nền đen mờ.
enum Label {
    static func draw(_ text: String, at point: CGPoint, centered: Bool = false) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let size = str.size()
        let x = centered ? point.x - size.width / 2 - 6 : point.x
        let bg = CGRect(x: x, y: point.y, width: size.width + 12, height: size.height + 4)
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 4, yRadius: 4).fill()
        str.draw(at: CGPoint(x: bg.minX + 6, y: bg.minY + 2))
    }
}
