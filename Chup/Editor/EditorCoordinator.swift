import AppKit
import ChupCore
import ImageIO

/// Mở cửa sổ chỉnh sửa cho một mục lịch sử; mỗi mục chỉ có một cửa sổ.
@MainActor
final class EditorCoordinator {
    private let prefs: Preferences
    private let history: HistoryStore
    private let output: OutputService
    private var windows: [UUID: EditorWindowController] = [:]
    /// Nút bánh răng trên thanh công cụ.
    var onOpenSettings: (() -> Void)?

    init(prefs: Preferences, history: HistoryStore, output: OutputService) {
        self.prefs = prefs
        self.history = history
        self.output = output
    }

    var hasUnsavedChanges: Bool { windows.values.contains { $0.state.isDirty && !$0.state.readOnly } }

    /// Hỏi lưu từng cửa sổ chưa lưu khi thoát app. `false` = người dùng huỷ thoát.
    func confirmQuit() async -> Bool {
        for controller in windows.values where controller.state.isDirty {
            if !(await controller.confirmBeforeQuit()) { return false }
        }
        return true
    }

    /// Mở trình chỉnh sửa; `translate` thì dịch ngay (dùng lại `lines` nếu đã nhận chữ trước).
    func open(_ itemID: UUID, translate: Bool = false, lines: [RecognizedLine]? = nil) async {
        if let existing = windows[itemID] {
            existing.bringToFront()
            if translate { existing.translate(replace: true) }
            return
        }
        // Lấy bản mới nhất của mục (kích thước có thể đã đổi sau lần sửa trước).
        guard let item = await history.items.first(where: { $0.id == itemID }) else {
            return alert("Ảnh không còn trong lịch sử", "Có thể ảnh đã bị xoá hoặc quá hạn lưu giữ.")
        }
        let url = await history.imageURL(for: itemID)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let base = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return alert("Ảnh gốc không còn", "Không tìm thấy ảnh gốc của mục này trong lịch sử.")
        }

        let empty = AnnotationDocument(historyID: itemID, canvasSize: CGSize(width: base.width, height: base.height))
        var document = empty
        var readOnly = false
        var notice: String?
        switch await history.loadDocument(for: itemID) {
        case .none: break
        case .loaded(let doc): document = doc
        case .corrupt: notice = "Không đọc được nét vẽ cũ. Ảnh được mở lại từ bản gốc."
        case .unsupported(let v):
            readOnly = true
            notice = "Nét vẽ được lưu bởi phiên bản Framewise mới hơn (định dạng \(v)). Chỉ xem, không sửa được."
        }
        // Tài liệu phải khớp ảnh gốc; không khớp thì coi như chưa có nét vẽ.
        if document.canvasSize != empty.canvasSize { document = empty }

        let state = EditorState(item: item, base: base, document: document, readOnly: readOnly, prefs: prefs)
        state.notice = notice
        let saver = EditorSaver(state: state, history: history, output: output, prefs: prefs)
        let controller = EditorWindowController(state: state, saver: saver, output: output, prefs: prefs)
        controller.onOpenSettings = onOpenSettings
        controller.onClose = { [weak self] in self?.windows[itemID] = nil }
        windows[itemID] = controller
        controller.bringToFront()
        if translate, !readOnly {
            controller.translator.cachedLines = lines
            controller.translate(replace: true)
        }
    }

    func controller(for id: UUID) -> EditorWindowController? { windows[id] }

    #if DEBUG
    func canvas(for id: UUID) -> CanvasView? { windows[id]?.canvas }
    #endif

    private func alert(_ title: String, _ message: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        NSApp.activate()
        a.runModal()
    }
}
