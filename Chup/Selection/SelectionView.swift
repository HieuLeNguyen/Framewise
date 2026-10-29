import AppKit
import ChupCore

/// Vẽ ảnh đóng băng của một màn hình, vùng đang chọn hoặc cửa sổ đang được tô sáng.
final class SelectionView: NSView {
    let snapshot: DisplaySnapshot
    weak var controller: SelectionController?

    private var dragStart: CGPoint?
    private var selection: CGRect?
    private var trackingArea: NSTrackingArea?

    init(snapshot: DisplaySnapshot, controller: SelectionController) {
        self.snapshot = snapshot
        self.controller = controller
        super.init(frame: CGRect(origin: .zero, size: snapshot.frame.size))
    }

    required init?(coder: NSCoder) { fatalError("không dùng") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    // MARK: - Vẽ

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let controller else { return }
        ctx.draw(snapshot.image, in: bounds)
        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()

        switch controller.mode {
        case .region:
            if let selection {
                drawClear(selection, in: ctx)
                let px = Geometry.pixelRect(forSelection: selection, screenSizeInPoints: bounds.size, scale: snapshot.scale)
                if !px.isNull {
                    Label.draw("\(Int(px.width)) × \(Int(px.height))", at: labelOrigin(below: selection))
                }
            }
            if let mouse = localMouse() {
                Magnifier.draw(image: snapshot.image, scale: snapshot.scale, at: mouse, in: bounds)
            }
        case .window:
            if let target = controller.windowUnderMouse() {
                let local = target.cocoaFrame.offsetBy(dx: -snapshot.frame.minX, dy: -snapshot.frame.minY)
                    .intersection(bounds)
                if !local.isNull {
                    drawClear(local, in: ctx)
                    NSColor.controlAccentColor.withAlphaComponent(0.25).setFill()
                    local.fill(using: .sourceOver)
                }
            }
        }
    }

    /// Vẽ lại ảnh gốc (không phủ tối) trong vùng, kèm viền trắng 1 điểm.
    private func drawClear(_ rect: CGRect, in ctx: CGContext) {
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.draw(snapshot.image, in: bounds)
        ctx.restoreGState()
        NSColor.white.setStroke()
        let path = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
        path.lineWidth = 1
        path.stroke()
    }

    private func labelOrigin(below rect: CGRect) -> CGPoint {
        let y = rect.minY - 24 >= 0 ? rect.minY - 24 : rect.minY + 6
        return CGPoint(x: rect.minX, y: y)
    }

    private func localMouse() -> CGPoint? {
        let global = NSEvent.mouseLocation
        guard snapshot.frame.contains(global) else { return nil }
        return CGPoint(x: global.x - snapshot.frame.minX, y: global.y - snapshot.frame.minY)
    }

    // MARK: - Sự kiện

    override func mouseMoved(with event: NSEvent) { controller?.refreshAll() }

    override func mouseDown(with event: NSEvent) {
        guard let controller else { return }
        let p = convert(event.locationInWindow, from: nil)
        switch controller.mode {
        case .region:
            dragStart = p
            selection = nil
        case .window:
            controller.finishWithWindowUnderMouse()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard controller?.mode == .region, let dragStart else { return }
        let p = convert(event.locationInWindow, from: nil)
        selection = Geometry.rect(from: dragStart, to: p).intersection(bounds)
        controller?.refreshAll()
    }

    override func mouseUp(with event: NSEvent) {
        guard controller?.mode == .region, let dragStart else { return }
        let rect = Geometry.rect(from: dragStart, to: convert(event.locationInWindow, from: nil))
        self.dragStart = nil
        // Cú bấm (không kéo) thì bỏ qua, chờ kéo lại.
        guard !Geometry.isClick(rect) else {
            selection = nil
            needsDisplay = true
            return
        }
        let px = Geometry.pixelRect(forSelection: rect, screenSizeInPoints: bounds.size, scale: snapshot.scale)
        guard !px.isNull else { return }
        controller?.finish(.region(snapshot: snapshot, pixelRect: px))
    }

    override func rightMouseDown(with event: NSEvent) { controller?.finish(.cancelled) }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: controller?.finish(.cancelled)        // Esc
        case 49:                                       // Space
            dragStart = nil
            selection = nil
            controller?.toggleMode()
        default: super.keyDown(with: event)
        }
    }

    func clearSelection() {
        dragStart = nil
        selection = nil
    }
}
