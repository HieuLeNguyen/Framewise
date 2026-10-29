import AppKit
import ChupCore

/// Trạng thái của một cửa sổ chỉnh sửa. Mọi thay đổi tài liệu đi qua `commit` để hoàn tác được.
@MainActor @Observable
final class EditorState {
    let item: HistoryItem
    let base: CGImage
    let readOnly: Bool
    private let prefs: Preferences

    private(set) var undo: UndoStack<AnnotationDocument>
    var document: AnnotationDocument { undo.current }
    private(set) var tool: EditorTool = .arrow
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

    func markSaved() { isDirty = false }

    func selectTool(_ t: EditorTool) {
        tool = t
        if t != .select { selection = nil }
        style = prefs.style(for: t)
    }

    var selectedAnnotation: Annotation? {
        guard let selection else { return nil }
        return document.annotations.first { $0.id == selection }
    }

    /// Đổi thuộc tính: sửa nét đang chọn (một bước hoàn tác) và nhớ làm mặc định của công cụ tương ứng.
    func updateStyle(_ s: AnnotationStyle) {
        if let selected = selectedAnnotation, let i = document.annotations.firstIndex(where: { $0.id == selected.id }) {
            var doc = document
            doc.annotations[i].style = s
            commit(doc)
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

    private func dropStaleSelection() {
        if let selection, !document.annotations.contains(where: { $0.id == selection }) { self.selection = nil }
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
        case .unknown: nil
        }
    }
}
