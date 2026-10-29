import AppKit
import ScreenCaptureKit

/// `@unchecked Sendable`: CGImage và SCWindow là dữ liệu bất biến sau khi tạo, an toàn khi chuyển luồng.
enum SelectionResult: @unchecked Sendable {
    case region(snapshot: DisplaySnapshot, pixelRect: CGRect)
    case window(SCWindow)
    case cancelled
}

/// Điều khiển một lượt chọn vùng/cửa sổ trên mọi màn hình.
@MainActor
final class SelectionController {
    enum Mode { case region, window }

    private(set) var mode: Mode = .region
    private var windows: [CatalogWindow] = []
    private var overlays: [SelectionOverlayWindow] = []
    private var views: [SelectionView] = []
    private var continuation: CheckedContinuation<SelectionResult, Never>?
    private var screenObserver: NSObjectProtocol?

    func run(snapshots: [DisplaySnapshot], windows: [CatalogWindow], startInWindowMode: Bool) async -> SelectionResult {
        guard continuation == nil, !snapshots.isEmpty else { return .cancelled }
        self.windows = windows
        mode = startInWindowMode ? .window : .region

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            showOverlays(snapshots)
        }
    }

    private func showOverlays(_ snapshots: [DisplaySnapshot]) {
        NSApp.activate()
        let mouse = NSEvent.mouseLocation
        for snapshot in snapshots {
            let window = SelectionOverlayWindow(frame: snapshot.frame)
            let view = SelectionView(snapshot: snapshot, controller: self)
            window.contentView = view
            overlays.append(window)
            views.append(view)
            window.orderFrontRegardless()
        }
        // Màn hình chứa con trỏ nhận bàn phím.
        let keyIndex = snapshots.firstIndex { $0.frame.contains(mouse) } ?? 0
        overlays[keyIndex].makeKeyAndOrderFront(nil)
        overlays[keyIndex].makeFirstResponder(views[keyIndex])
        NSCursor.crosshair.set()

        // Đổi cấu hình màn hình giữa chừng thì ảnh đóng băng không còn đúng: huỷ.
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish(.cancelled) }
        }
    }

    func refreshAll() {
        views.forEach { $0.needsDisplay = true }
    }

    func toggleMode() {
        mode = mode == .region ? .window : .region
        views.forEach { $0.clearSelection() }
        refreshAll()
    }

    /// Cửa sổ trên cùng nằm dưới con trỏ (danh sách đã xếp từ trên xuống).
    func windowUnderMouse() -> CatalogWindow? {
        let mouse = NSEvent.mouseLocation
        return windows.first { $0.cocoaFrame.contains(mouse) }
    }

    func finishWithWindowUnderMouse() {
        guard let target = windowUnderMouse() else { return }
        finish(.window(target.window))
    }

    func finish(_ result: SelectionResult) {
        guard let continuation else { return }
        self.continuation = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        overlays.forEach { $0.orderOut(nil) }
        overlays.removeAll()
        views.removeAll()
        windows.removeAll()
        NSCursor.arrow.set()
        continuation.resume(returning: result)
    }
}
