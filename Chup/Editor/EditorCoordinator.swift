import AppKit
import ChupCore
import ImageIO

/// Mở cửa sổ chỉnh sửa cho một mục lịch sử; mỗi mục chỉ có một cửa sổ.
@MainActor
final class EditorCoordinator {
    private let prefs: Preferences
    private let history: HistoryStore
    private var windows: [UUID: EditorWindowController] = [:]

    init(prefs: Preferences, history: HistoryStore) {
        self.prefs = prefs
        self.history = history
    }

    func open(_ itemID: UUID) async {
        if let existing = windows[itemID] {
            existing.bringToFront()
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
            notice = "Nét vẽ được lưu bởi phiên bản Chụp mới hơn (định dạng \(v)). Chỉ xem, không sửa được."
        }
        // Tài liệu phải khớp ảnh gốc; không khớp thì coi như chưa có nét vẽ.
        if document.canvasSize != empty.canvasSize { document = empty }

        let state = EditorState(item: item, base: base, document: document, readOnly: readOnly, prefs: prefs)
        state.notice = notice
        let controller = EditorWindowController(state: state)
        controller.onClose = { [weak self] in self?.windows[itemID] = nil }
        windows[itemID] = controller
        controller.bringToFront()
    }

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
