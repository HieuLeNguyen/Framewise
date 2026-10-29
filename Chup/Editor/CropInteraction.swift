import AppKit
import ChupCore

/// Công cụ Cắt: khung cắt có 8 tay nắm, tỉ lệ cố định tuỳ chọn, Enter áp dụng, Esc huỷ.
extension CanvasView {
    private var fullSource: CGRect { CGRect(origin: .zero, size: state.document.canvasSize) }

    /// Khung cắt hiện tại (khởi tạo từ tài liệu khi mới vào công cụ).
    var currentCrop: CGRect {
        if let cropDraft { return cropDraft }
        let initial = state.document.crop ?? fullSource
        cropDraft = initial
        return initial
    }

    /// Tỉ lệ rộng/cao ở toạ độ nguồn ứng với tỉ lệ nhìn thấy đã chọn.
    private var sourceAspect: CGFloat? {
        guard let r = state.cropAspect.ratio else { return nil }
        return (state.document.rotation == .r90 || state.document.rotation == .r270) ? 1 / r : r
    }

    func beginCropDrag(at v: CGPoint, source p: CGPoint) {
        let crop = currentCrop
        let handles = AnnotationGeometry.handles(of: Annotation(kind: .rect(crop), style: AnnotationStyle()))
        if let h = handles.first(where: { hypot(sourceToView($0.value).x - v.x, sourceToView($0.value).y - v.y) <= 8 })?.key {
            drag = .cropResizing(original: crop, handle: h)
        } else if crop.contains(p), crop != fullSource {
            // Khung đang phủ cả ảnh thì kéo bên trong là vẽ khung mới, không phải di chuyển.
            drag = .cropMoving(original: crop, start: p)
        } else {
            drag = .cropCreating(start: clamp(p))
        }
    }

    func updateCropDrag(to p: CGPoint) {
        switch drag {
        case let .cropCreating(start):
            var r = Geometry.rect(from: start, to: clamp(p))
            if let a = sourceAspect { r = Self.fit(aspect: a, from: start, toward: clamp(p)) }
            cropDraft = r.intersection(fullSource)
        case let .cropMoving(original, start):
            var r = original.offsetBy(dx: p.x - start.x, dy: p.y - start.y)
            r.origin.x = min(max(r.minX, 0), fullSource.width - r.width)
            r.origin.y = min(max(r.minY, 0), fullSource.height - r.height)
            cropDraft = r
        case let .cropResizing(original, handle):
            let resized = AnnotationGeometry.resizing(Annotation(kind: .rect(original), style: AnnotationStyle()),
                                                      handle: handle, to: clamp(p), constrain: sourceAspect != nil)
            if case let .rect(r) = resized.kind { cropDraft = r.intersection(fullSource) }
        default:
            break
        }
    }

    /// Khung theo tỉ lệ `aspect`, neo ở `start`, kéo về phía `p`.
    private static func fit(aspect: CGFloat, from start: CGPoint, toward p: CGPoint) -> CGRect {
        var w = abs(p.x - start.x), h = abs(p.y - start.y)
        if h == 0 || w / h > aspect { w = h * aspect } else { h = w / aspect }
        return Geometry.rect(from: start, to: CGPoint(x: start.x + (p.x >= start.x ? w : -w), y: start.y + (p.y >= start.y ? h : -h)))
    }

    private func clamp(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, 0), fullSource.width), y: min(max(p.y, 0), fullSource.height))
    }

    /// Đổi tỉ lệ: lấy khung lớn nhất đúng tỉ lệ nằm giữa khung hiện tại.
    func applyAspectToDraft() {
        guard let a = sourceAspect else { return }
        let c = currentCrop
        var w = c.width, h = c.height
        if w / h > a { w = h * a } else { h = w / a }
        cropDraft = CGRect(x: c.midX - w / 2, y: c.midY - h / 2, width: w, height: h)
        needsDisplay = true
    }

    func applyCrop() {
        let r = currentCrop.integral.intersection(fullSource)
        var doc = state.document
        doc.crop = (r.isNull || r.width < 4 || r.height < 4 || r == fullSource) ? nil : r
        cropDraft = nil
        state.commit(doc)
        state.selectTool(state.previousTool)
    }

    func cancelCrop() {
        cropDraft = nil
        state.selectTool(state.previousTool)
    }

    // MARK: - Vẽ khung cắt

    func drawCropOverlay() {
        let crop = currentCrop
        let corners = [CGPoint(x: crop.minX, y: crop.minY), CGPoint(x: crop.maxX, y: crop.minY),
                       CGPoint(x: crop.maxX, y: crop.maxY), CGPoint(x: crop.minX, y: crop.maxY)].map(sourceToView)
        let frame = NSBezierPath()
        frame.move(to: corners[0])
        corners.dropFirst().forEach { frame.line(to: $0) }
        frame.close()

        // Phủ tối phần bị cắt bỏ
        let dim = NSBezierPath(rect: imageRectInView)
        dim.append(frame)
        dim.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.5).setFill()
        dim.fill()

        // Lưới 3×3
        NSColor.white.withAlphaComponent(0.35).setStroke()
        for i in 1...2 {
            let t = CGFloat(i) / 3
            let grid = NSBezierPath()
            grid.move(to: sourceToView(CGPoint(x: crop.minX + crop.width * t, y: crop.minY)))
            grid.line(to: sourceToView(CGPoint(x: crop.minX + crop.width * t, y: crop.maxY)))
            grid.move(to: sourceToView(CGPoint(x: crop.minX, y: crop.minY + crop.height * t)))
            grid.line(to: sourceToView(CGPoint(x: crop.maxX, y: crop.minY + crop.height * t)))
            grid.lineWidth = 1
            grid.stroke()
        }
        NSColor.white.setStroke()
        frame.lineWidth = 1.5
        frame.stroke()

        for (_, p) in AnnotationGeometry.handles(of: Annotation(kind: .rect(crop), style: AnnotationStyle())) {
            let v = sourceToView(p)
            let r = CGRect(x: v.x - 5, y: v.y - 5, width: 10, height: 10)
            NSColor.white.setFill()
            NSBezierPath(roundedRect: r, xRadius: 2, yRadius: 2).fill()
        }

        // Kích thước đầu ra theo pixel
        let size = "\(Int(crop.width.rounded())) × \(Int(crop.height.rounded()))"
        let label = NSAttributedString(string: size, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.white,
        ])
        let top = corners.max { $0.y < $1.y } ?? corners[0]
        let left = corners.min { $0.x < $1.x } ?? corners[0]
        let bg = CGRect(x: left.x, y: top.y + 6, width: label.size().width + 12, height: label.size().height + 4)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 4, yRadius: 4).fill()
        label.draw(at: CGPoint(x: bg.minX + 6, y: bg.minY + 2))
    }
}
