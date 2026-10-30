import AppKit
import ChupCore

/// Panel trong suốt nằm đúng trên vùng đã chọn. Không kích hoạt app; nhận phím khi chưa ghim.
final class LensWindow: NSPanel {
    var allowsKey = true

    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// Vẽ khối dịch đè tại chỗ, vạch nhấn, viền khung. Chỗ không có khối để trong suốt (thấy nội dung thật).
final class LensView: NSView {
    let model: LensModel
    /// pixel ảnh vùng / điểm
    let scale: CGFloat
    var onKey: ((NSEvent) -> Bool)?

    private let renderer = AnnotationRenderer()

    init(frame: CGRect, model: LensModel, scale: CGFloat) {
        self.model = model
        self.scale = scale
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("không dùng") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Khung khối theo điểm của view.
    func viewRect(_ i: Int) -> CGRect {
        let r = model.blocks[i].rect
        return CGRect(x: r.minX / scale, y: r.minY / scale, width: r.width / scale, height: r.height / scale)
    }

    func blockIndex(at point: CGPoint) -> Int? {
        model.blocks.indices.last { viewRect($0).contains(point) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let accent = NSColor.controlAccentColor
        if !model.showOriginal {
            for (i, block) in model.blocks.enumerated() {
                let r = viewRect(i)
                if model.selection.indices.contains(i) {
                    // Khối chọn: để lộ chữ gốc bên dưới, phủ màu nhấn nhạt và viền.
                    ctx.setFillColor(accent.withAlphaComponent(0.18).cgColor)
                    ctx.fill(r)
                    ctx.setStrokeColor(accent.cgColor)
                    ctx.setLineWidth(1.5)
                    ctx.stroke(r.insetBy(dx: 0.75, dy: 0.75))
                    continue
                }
                ctx.saveGState()
                ctx.scaleBy(x: 1 / scale, y: 1 / scale)
                renderer.draw(Annotation(kind: .translation(block), style: AnnotationStyle()), in: ctx)
                ctx.restoreGState()
                // Vạch nhấn sát bên trái khối (không đè chữ) để nhận ra chữ dịch.
                let bar = CGRect(x: max(1.5, r.minX - 4), y: r.minY + 3, width: 2.5, height: max(0, r.height - 6))
                ctx.setFillColor(accent.cgColor)
                ctx.addPath(CGPath(roundedRect: bar, cornerWidth: 1.25, cornerHeight: min(1.25, bar.height / 2), transform: nil))
                ctx.fillPath()
            }
        }
        // Viền khung: nét đứt khi chưa ghim, nét liền khi ghim.
        ctx.setStrokeColor(accent.cgColor)
        ctx.setLineWidth(1.5)
        if !model.pinned { ctx.setLineDash(phase: 0, lengths: [5, 3]) }
        ctx.stroke(bounds.insetBy(dx: 0.75, dy: 0.75))
        ctx.setLineDash(phase: 0, lengths: [])
        if model.pinned {
            ctx.setFillColor(accent.cgColor)
            ctx.fillEllipse(in: CGRect(x: 5, y: 5, width: 6, height: 6))
        }
    }

    // MARK: - Chuột: rê để xem chữ gốc, kéo để bôi đen

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        let i = blockIndex(at: convert(event.locationInWindow, from: nil))
        if model.hovered != i { model.hovered = i }
    }

    override func mouseExited(with event: NSEvent) {
        if model.hovered != nil { model.hovered = nil }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        if let i = blockIndex(at: convert(event.locationInWindow, from: nil)) {
            model.selection.begin(i)
        } else {
            model.selection.clear()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let i = blockIndex(at: p) ?? nearestBlock(toY: p.y) { model.selection.extend(to: i) }
        model.hovered = nil
    }

    /// Kéo qua khoảng trống giữa các khối: lấy khối gần nhất theo chiều dọc.
    private func nearestBlock(toY y: CGFloat) -> Int? {
        model.blocks.indices.min { abs(viewRect($0).midY - y) < abs(viewRect($1).midY - y) }
    }

    override func keyDown(with event: NSEvent) {
        if onKey?(event) != true { super.keyDown(with: event) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        onKey?(event) == true || super.performKeyEquivalent(with: event)
    }
}
