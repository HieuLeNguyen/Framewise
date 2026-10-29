import AppKit
import ChupCore

/// Trạng thái của một cửa sổ chỉnh sửa. Mọi thay đổi tài liệu đi qua `commit` để hoàn tác được.
@MainActor @Observable
final class EditorState {
    private(set) var item: HistoryItem
    let base: CGImage
    let readOnly: Bool
    private let prefs: Preferences

    private(set) var undo: UndoStack<AnnotationDocument>
    var document: AnnotationDocument { undo.current }
    private(set) var tool: EditorTool = .arrow
    /// Công cụ trước khi vào Cắt, để quay lại sau khi áp dụng/huỷ.
    private(set) var previousTool: EditorTool = .arrow
    var cropAspect: CropAspect = .free
    var selection: UUID?
    private(set) var style: AnnotationStyle
    private(set) var isDirty = false
    var saveError: String?
    /// Thông báo một lần khi mở (ví dụ nét vẽ cũ bị hỏng).
    var notice: String?

    init(item: HistoryItem, base: CGImage, document: AnnotationDocument, readOnly: Bool, prefs: Preferences) {
        self.item = item
        self.base = base
        self.readOnly = readOnly
        self.prefs = prefs
        undo = UndoStack(document)
        style = prefs.style(for: .arrow)
    }

    var canUndo: Bool { undo.canUndo }
    var canRedo: Bool { undo.canRedo }
    var annotationShadow: Bool { prefs.annotationShadow }

    func commit(_ doc: AnnotationDocument) {
        guard !readOnly, doc != undo.current else { return }
        undo.push(doc)
        isDirty = true
    }

    func performUndo() {
        undo.undo()
        isDirty = true
        dropStaleSelection()
    }

    func performRedo() {
        undo.redo()
        isDirty = true
        dropStaleSelection()
    }

    func markSaved(exportedPath: String?) {
        isDirty = false
        if let exportedPath { item.exportedPath = exportedPath }
    }

    func selectTool(_ t: EditorTool) {
        if t == .crop, tool != .crop { previousTool = tool }
        tool = t
        if t != .select { selection = nil }
        style = prefs.style(for: t)
    }

    /// Kiểu đang hiển thị ở thanh dưới: của nét đang chọn, hoặc của công cụ hiện tại.
    var currentStyle: AnnotationStyle { selectedAnnotation?.style ?? style }
    /// Công cụ quyết định các thuộc tính hiện ở thanh dưới.
    var styleTool: EditorTool { selectedAnnotation.flatMap { EditorTool.tool(for: $0.kind) } ?? tool }

    private var styleSession = false
    private var styleSessionPushed = false

    /// Bắt đầu/kết thúc một lần kéo thanh trượt: mọi thay đổi trong lúc kéo gộp thành một bước hoàn tác.
    func beginStyleChange() { styleSession = true; styleSessionPushed = false }
    func endStyleChange() { styleSession = false; styleSessionPushed = false }

    var selectedAnnotation: Annotation? {
        guard let selection else { return nil }
        return document.annotations.first { $0.id == selection }
    }

    /// Đổi thuộc tính: sửa nét đang chọn (một bước hoàn tác) và nhớ làm mặc định của công cụ tương ứng.
    func updateStyle(_ s: AnnotationStyle) {
        if let selected = selectedAnnotation, let i = document.annotations.firstIndex(where: { $0.id == selected.id }) {
            var doc = document
            doc.annotations[i].style = s
            if styleSession, styleSessionPushed {
                undo.replaceCurrent(doc)
            } else {
                commit(doc)
                styleSessionPushed = styleSession
            }
            if let t = EditorTool.tool(for: selected.kind) { prefs.setStyle(s, for: t) }
            if tool == EditorTool.tool(for: selected.kind) { style = s }
        } else {
            style = s
            prefs.setStyle(s, for: tool)
        }
    }

    /// Kiểu cho nét mới: theo công cụ, áp tuỳ chọn bóng đổ chung.
    func styleForNewAnnotation() -> AnnotationStyle {
        var s = style
        if !prefs.annotationShadow { s.shadow = false }
        return s
    }

    // MARK: - Xoay, lật (mỗi lần là một bước hoàn tác)

    func rotate(clockwise: Bool) {
        var doc = document
        doc.rotation = clockwise ? doc.rotation.clockwise : doc.rotation.counterClockwise
        commit(doc)
    }

    func flip(horizontal: Bool) {
        var doc = document
        // Lật áp sau khi xoay nên luôn đúng theo chiều nhìn thấy trên màn hình.
        if horizontal { doc.flipH.toggle() } else { doc.flipV.toggle() }
        commit(doc)
    }

    private func dropStaleSelection() {
        if let selection, !document.annotations.contains(where: { $0.id == selection }) { self.selection = nil }
    }
}

/// Tỉ lệ khung cắt, tính theo hướng nhìn thấy (sau xoay).
enum CropAspect: String, CaseIterable, Identifiable {
    case free, square, fourThree, sixteenNine
    var id: String { rawValue }
    var ratio: CGFloat? {
        switch self {
        case .free: nil
        case .square: 1
        case .fourThree: 4.0 / 3
        case .sixteenNine: 16.0 / 9
        }
    }
    var label: String {
        switch self {
        case .free: "Tự do"
        case .square: "1:1"
        case .fourThree: "4:3"
        case .sixteenNine: "16:9"
        }
    }
}

extension EditorTool {
    /// Công cụ đã tạo ra loại nét này (để nhớ kiểu nét khi sửa nét đang chọn).
    static func tool(for kind: Annotation.Kind) -> EditorTool? {
        switch kind {
        case .arrow: .arrow
        case .line: .line
        case .rect: .rect
        case .ellipse: .ellipse
        case .pen: .pen
        case .highlight: .highlight
        case .text: .text
        case .counter: .counter
        case .redact: .redact
        case .translation, .unknown: nil
        }
    }
}
