import AppKit
import ChupCore

/// Lớp phủ của một màn hình. Dùng Core Animation: lớp tối có "lỗ" ở vùng chọn, viền,
/// tô sáng cửa sổ. Di chuột chỉ đổi path của layer, không vẽ lại cả màn hình.
final class SelectionView: NSView {
    let target: DisplayTarget
    weak var controller: SelectionController?

    private let imageLayer = CALayer()
    private let dimLayer = CAShapeLayer()
    private let highlightLayer = CAShapeLayer()
    private let borderLayer = CAShapeLayer()
    private let sizeLabel = SizeLabelView()

    private var dragStart: CGPoint?
    private(set) var selection: CGRect?
    private var trackingArea: NSTrackingArea?

    init(target: DisplayTarget, controller: SelectionController) {
        self.target = target
        self.controller = controller
        super.init(frame: CGRect(origin: .zero, size: target.frame.size))
        wantsLayer = true
        guard let root = layer else { return }

        imageLayer.frame = bounds
        imageLayer.contents = target.frozenImage           // nil ở chế độ sống: nhìn xuyên xuống màn hình thật
        imageLayer.contentsGravity = .resize
        dimLayer.fillColor = NSColor.black.withAlphaComponent(0.35).cgColor
        dimLayer.fillRule = .evenOdd
        highlightLayer.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.25).cgColor
        borderLayer.fillColor = nil
        borderLayer.strokeColor = NSColor.white.cgColor
        borderLayer.lineWidth = 1
        [imageLayer, dimLayer, highlightLayer, borderLayer].forEach(root.addSublayer)

        sizeLabel.isHidden = true
        addSubview(sizeLabel)
        update()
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

    // MARK: - Cập nhật hiển thị

    func update() {
        guard let controller else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        var hole: CGRect?
        switch controller.mode {
        case .region:
            hole = selection
        case .window:
            hole = controller.windowUnderMouse().map {
                $0.cocoaFrame.offsetBy(dx: -target.frame.minX, dy: -target.frame.minY).intersection(bounds)
            }.flatMap { $0.isNull ? nil : $0 }
        }

        let dim = CGMutablePath()
        dim.addRect(bounds)
        if let hole { dim.addRect(hole) }
        dimLayer.path = dim
        borderLayer.path = hole.map { CGPath(rect: $0.insetBy(dx: 0.5, dy: 0.5), transform: nil) }
        highlightLayer.path = controller.mode == .window ? hole.map { CGPath(rect: $0, transform: nil) } : nil

        // Nhãn kích thước theo pixel
        if controller.mode == .region, let selection,
           case let px = Geometry.pixelRect(forSelection: selection, screenSizeInPoints: bounds.size, scale: target.scale),
           !px.isNull {
            sizeLabel.text = "\(Int(px.width)) × \(Int(px.height))"
            let y = selection.minY - sizeLabel.frame.height - 6 >= 0 ? selection.minY - sizeLabel.frame.height - 6 : selection.minY + 6
            sizeLabel.setFrameOrigin(CGPoint(x: selection.minX, y: y))
            sizeLabel.isHidden = false
        } else {
            sizeLabel.isHidden = true
        }

        CATransaction.commit()
    }

    // MARK: - Sự kiện

    override func mouseMoved(with event: NSEvent) { controller?.mouseMoved() }

    override func mouseDown(with event: NSEvent) {
        guard let controller else { return }
        switch controller.mode {
        case .region:
            selftest("mouseDown")
            dragStart = convert(event.locationInWindow, from: nil)
            selection = nil
        case .window:
            controller.finishWithWindowUnderMouse()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard controller?.mode == .region, let dragStart else { return }
        selection = Geometry.rect(from: dragStart, to: convert(event.locationInWindow, from: nil)).intersection(bounds)
        controller?.mouseMoved()
    }

    override func mouseUp(with event: NSEvent) {
        selftest("mouseUp start=\(String(describing: self.dragStart))")
        guard controller?.mode == .region, let dragStart else { return }
        let rect = Geometry.rect(from: dragStart, to: convert(event.locationInWindow, from: nil))
        self.dragStart = nil
        // Cú bấm (không kéo) thì bỏ qua, chờ kéo lại.
        guard !Geometry.isClick(rect) else {
            selection = nil
            update()
            return
        }
        let px = Geometry.pixelRect(forSelection: rect, screenSizeInPoints: bounds.size, scale: target.scale)
        guard !px.isNull else { return }
        controller?.finish(.region(target: target, pixelRect: px))
    }

    override func rightMouseDown(with event: NSEvent) { controller?.finish(.cancelled) }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: controller?.finish(.cancelled)        // Esc
        case 49: controller?.toggleMode()              // Space
        default: super.keyDown(with: event)
        }
    }

    func clearSelection() {
        dragStart = nil
        selection = nil
    }
}
