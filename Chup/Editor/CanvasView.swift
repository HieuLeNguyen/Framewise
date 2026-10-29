import AppKit
import ChupCore

/// Vùng vẽ của trình chỉnh sửa. Ảnh nền + các nét đã xong được lưu đệm thành một CGImage;
/// mỗi sự kiện chuột chỉ vẽ thêm nét đang thao tác, khung chọn và tay nắm.
@MainActor
final class CanvasView: NSView {
    let state: EditorState
    let renderer = AnnotationRenderer()
    var viewport = ViewportTransform(zoom: 1, offset: .zero)
    /// Đang ở chế độ vừa cửa sổ: đổi kích thước cửa sổ thì vừa lại.
    var fitMode = true

    /// Nét đang vẽ hoặc đang được kéo/đổi kích thước (vẽ trực tiếp, không qua bộ đệm).
    var transient: Annotation?
    /// Nét đang được sửa: ẩn khỏi bộ đệm để không vẽ trùng.
    var excludedID: UUID? {
        didSet { if excludedID != oldValue { needsDisplay = true } }
    }
    var drag: CanvasDrag = .none
    var spaceDown = false
    /// Khung cắt đang chỉnh (toạ độ nguồn), chỉ có khi ở công cụ Cắt.
    var cropDraft: CGRect?
    /// Khoá bố cục lần trước: đổi khung cắt/xoay/lật hoặc vào/ra công cụ Cắt thì vừa lại cửa sổ.
    private var layoutKey: String = ""
    /// ⌘Z, ⌘C, ⌘S… chuyển lên cửa sổ.
    var commandHandler: ((EditorCommand) -> Void)?
    /// Đang nhận chữ/dịch: Esc huỷ dịch thay vì đóng cửa sổ.
    var isTranslating: (() -> Bool)?
    /// Ô gõ chữ đang mở (Nhiệm vụ 14).
    var textEditor: TextEditorSession?

    private var cacheImage: CGImage?
    private var cacheDoc: AnnotationDocument?
    private var cacheExcluded: UUID?

    init(state: EditorState) {
        self.state = state
        super.init(frame: CGRect(x: 0, y: 0, width: 900, height: 600))
        wantsLayer = true
        // Từ macOS 14 view không tự cắt phần vẽ tràn khung: không cắt thì ảnh phóng to đè lên thanh công cụ.
        clipsToBounds = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        observeState()
    }

    required init?(coder: NSCoder) { fatalError("không dùng") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Vẽ lại khi tài liệu, nét chọn hoặc công cụ đổi (kể cả đổi từ thanh công cụ SwiftUI).
    private func observeState() {
        withObservationTracking {
            _ = state.document
            _ = state.selection
            _ = state.tool
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.refitIfGeometryChanged()
                self?.needsDisplay = true
                self?.window?.invalidateCursorRects(for: self!)
                self?.observeState()
            }
        }
    }

    // MARK: - Toạ độ

    var isCropping: Bool { state.tool == .crop && !state.readOnly }
    /// Tài liệu đang hiển thị: khi ở công cụ Cắt thì bỏ khung cắt để thấy toàn ảnh.
    var displayDocument: AnnotationDocument {
        var d = state.document
        if isCropping { d.crop = nil }
        return d
    }
    var displayTransform: DocumentTransform { displayDocument.transform }
    var outputSize: CGSize { displayTransform.outputSize }
    var imageRectInView: CGRect {
        CGRect(x: viewport.offset.x, y: viewport.offset.y - outputSize.height * viewport.zoom,
               width: outputSize.width * viewport.zoom, height: outputSize.height * viewport.zoom)
    }
    func viewToSource(_ v: CGPoint) -> CGPoint { displayTransform.toSource(viewport.toImage(v)) }
    func sourceToView(_ p: CGPoint) -> CGPoint { viewport.toView(displayTransform.toOutput(p)) }
    /// Số pixel nguồn trên một điểm màn hình (dung sai hit-test).
    var sourcePerPoint: CGFloat { 1 / viewport.zoom }

    // MARK: - Thu phóng

    private func refitIfGeometryChanged() {
        let d = state.document
        let key = "\(isCropping)|\(String(describing: d.crop))|\(d.rotation.rawValue)|\(d.flipH)|\(d.flipV)"
        guard key != layoutKey else { return }
        let firstTime = layoutKey.isEmpty
        layoutKey = key
        if !isCropping { cropDraft = nil }
        if !firstTime { fitToWindow() }
    }

    private var maxFitZoom: CGFloat { 1 / (window?.backingScaleFactor ?? 2) }

    func fitToWindow() {
        if isEditingText { layoutTextEditor() }
        fitMode = true
        viewport = .fit(image: outputSize, in: bounds.size, maxZoom: maxFitZoom)
        needsDisplay = true
    }

    func zoom(by factor: CGFloat, around anchor: CGPoint? = nil) {
        finishTextEditing()
        fitMode = false
        viewport = viewport.zoomed(by: factor, around: anchor ?? CGPoint(x: bounds.midX, y: bounds.midY))
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        if fitMode { fitToWindow() }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if fitMode { fitToWindow() }
    }

    override func magnify(with event: NSEvent) {
        zoom(by: 1 + event.magnification, around: convert(event.locationInWindow, from: nil))
    }

    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            zoom(by: event.scrollingDeltaY > 0 ? 1.1 : 1 / 1.1, around: convert(event.locationInWindow, from: nil))
            return
        }
        fitMode = false
        viewport.offset.x += event.scrollingDeltaX
        viewport.offset.y -= event.scrollingDeltaY
        needsDisplay = true
    }

    // MARK: - Vẽ

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        NSColor.underPageBackgroundColor.setFill()
        bounds.fill()

        let rect = imageRectInView
        if let image = cachedImage() {
            ctx.interpolationQuality = viewport.zoom >= 2 ? .none : .high
            ctx.draw(image, in: rect)
        }
        NSColor.separatorColor.setStroke()
        NSBezierPath(rect: rect.insetBy(dx: -0.5, dy: -0.5)).stroke()

        if let transient {
            ctx.saveGState()
            ctx.clip(to: rect)
            applySourceTransform(ctx)
            if case let .redact(r) = transient.kind {
                // Đang kéo vùng che: chỉ phủ xám; bộ lọc thật chạy khi thả chuột.
                ctx.setFillColor(CGColor(gray: 0.5, alpha: 0.6))
                ctx.fill(r.standardized)
            } else {
                renderer.draw(transient, in: ctx)
            }
            ctx.restoreGState()
        }
        if isCropping { drawCropOverlay() } else { drawSelection() }
    }

    /// Đưa context về toạ độ nguồn (gốc trên-trái ảnh gốc).
    func applySourceTransform(_ ctx: CGContext) {
        ctx.translateBy(x: viewport.offset.x, y: viewport.offset.y)
        ctx.scaleBy(x: viewport.zoom, y: -viewport.zoom)
        ctx.concatenate(displayTransform.affine)
    }

    /// Bộ đệm ở kích thước đầu ra; chỉ dựng lại khi tài liệu hoặc nét bị ẩn đổi.
    private func cachedImage() -> CGImage? {
        let doc = displayDocument
        if cacheImage == nil || cacheDoc != doc || cacheExcluded != excludedID {
            var visible = doc
            if let excludedID { visible.annotations.removeAll { $0.id == excludedID } }
            cacheImage = renderer.render(visible, base: state.base)
            cacheDoc = doc
            cacheExcluded = excludedID
        }
        return cacheImage
    }

    // MARK: - Khung chọn và tay nắm

    static let handleSize: CGFloat = 8

    private func drawSelection() {
        guard let selected = transient.flatMap({ $0.id == state.selection ? $0 : nil }) ?? state.selectedAnnotation else { return }
        let b = AnnotationGeometry.bounds(of: selected)
        guard !b.isNull else { return }
        let corners = [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.maxX, y: b.minY),
                       CGPoint(x: b.maxX, y: b.maxY), CGPoint(x: b.minX, y: b.maxY)].map(sourceToView)
        let outline = NSBezierPath()
        outline.move(to: corners[0])
        corners.dropFirst().forEach { outline.line(to: $0) }
        outline.close()
        outline.lineWidth = 1
        outline.setLineDash([4, 3], count: 2, phase: 0)
        NSColor.controlAccentColor.setStroke()
        outline.stroke()

        for (_, p) in AnnotationGeometry.handles(of: selected) {
            let v = sourceToView(p)
            let r = CGRect(x: v.x - Self.handleSize / 2, y: v.y - Self.handleSize / 2, width: Self.handleSize, height: Self.handleSize)
            NSColor.white.setFill()
            r.fill()
            NSColor.controlAccentColor.setStroke()
            NSBezierPath(rect: r.insetBy(dx: 0.5, dy: 0.5)).stroke()
        }
    }

    /// Tay nắm của nét đang chọn dưới điểm view (trong bán kính 6 điểm).
    func handle(at v: CGPoint) -> Handle? {
        guard let selected = state.selectedAnnotation else { return nil }
        return AnnotationGeometry.handles(of: selected).first { hypot(sourceToView($0.value).x - v.x, sourceToView($0.value).y - v.y) <= 6 }?.key
    }

    // MARK: - Con trỏ

    override func resetCursorRects() {
        let cursor: NSCursor = switch state.tool {
        case .select: .arrow
        case .text: .iBeam
        case .crop: .arrow
        default: .crosshair
        }
        addCursorRect(bounds, cursor: spaceDown ? .openHand : cursor)
    }
}

/// Thao tác chuột đang diễn ra trên canvas.
enum CanvasDrag {
    case none
    case panning(last: CGPoint)
    case creating(start: CGPoint)
    case moving(original: Annotation, start: CGPoint)
    case resizing(original: Annotation, handle: Handle)
    case cropCreating(start: CGPoint)
    case cropMoving(original: CGRect, start: CGPoint)
    case cropResizing(original: CGRect, handle: Handle)
}
