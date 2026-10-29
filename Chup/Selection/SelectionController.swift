import AppKit
import ScreenCaptureKit

/// `@unchecked Sendable`: CGImage và SCWindow là dữ liệu bất biến sau khi tạo, an toàn khi chuyển luồng.
enum SelectionResult: @unchecked Sendable {
    case region(target: DisplayTarget, pixelRect: CGRect)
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

    /// Lấy mẫu pixel cho kính lúp ở chế độ sống; mỗi lúc chỉ một yêu cầu, yêu cầu mới nhất thắng.
    private var sampler: ((DisplayTarget, CGRect) async -> CGImage?)?
    private var isSampling = false
    private var needsSample = false

    func run(targets: [DisplayTarget], windows: [CatalogWindow], startInWindowMode: Bool,
             sampler: @escaping (DisplayTarget, CGRect) async -> CGImage?) async -> SelectionResult {
        guard continuation == nil, !targets.isEmpty else { return .cancelled }
        self.windows = windows
        self.sampler = sampler
        mode = startInWindowMode ? .window : .region

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            showOverlays(targets)
        }
    }

    private func showOverlays(_ targets: [DisplayTarget]) {
        NSApp.activate()
        let mouse = NSEvent.mouseLocation
        for target in targets {
            let window = SelectionOverlayWindow(frame: target.frame)
            let view = SelectionView(target: target, controller: self)
            window.contentView = view
            overlays.append(window)
            views.append(view)
            window.orderFrontRegardless()
        }
        // Màn hình chứa con trỏ nhận bàn phím.
        let keyIndex = targets.firstIndex { $0.frame.contains(mouse) } ?? 0
        overlays[keyIndex].makeKeyAndOrderFront(nil)
        overlays[keyIndex].makeFirstResponder(views[keyIndex])
        NSCursor.crosshair.set()
        requestSample()

        // Đổi cấu hình màn hình giữa chừng thì toạ độ không còn đúng: huỷ.
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish(.cancelled) }
        }
    }

    func mouseMoved() {
        views.forEach { $0.update() }
        requestSample()
    }

    func toggleMode() {
        mode = mode == .region ? .window : .region
        views.forEach { $0.clearSelection(); $0.update() }
        requestSample()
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
        sampler = nil
        overlays.forEach { $0.orderOut(nil) }
        overlays.removeAll()
        views.removeAll()
        windows.removeAll()
        NSCursor.arrow.set()
        continuation.resume(returning: result)
    }

    #if DEBUG
    /// Tự kiểm thử: đưa chuỗi sự kiện kéo chuột (toạ độ Cocoa toàn cục) vào lớp phủ tương ứng.
    func selftestDrag(from a: CGPoint, to b: CGPoint) {
        guard let window = overlays.first(where: { $0.frame.contains(a) }) else { return selftest("drag: không có lớp phủ") }
        func send(_ type: NSEvent.EventType, _ p: CGPoint) {
            let local = CGPoint(x: p.x - window.frame.minX, y: p.y - window.frame.minY)
            if let e = NSEvent.mouseEvent(with: type, location: local, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                window.sendEvent(e)
            }
        }
        send(.leftMouseDown, a)
        for i in 1...10 { send(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * CGFloat(i) / 10, y: a.y + (b.y - a.y) * CGFloat(i) / 10)) }
        send(.leftMouseUp, b)
    }
    #endif

    // MARK: - Kính lúp sống

    private func requestSample() {
        guard mode == .region, sampler != nil else { return }
        guard !isSampling else { needsSample = true; return }
        guard let view = views.first(where: { $0.localMouse != nil && $0.target.frozenImage == nil }),
              let mouse = view.localMouse, let sampler else { return }
        let px = view.pixel(at: mouse)
        let rect = MagnifierView.sampleRect(around: px.x, px.y, in: view.target.pixelSize)
        isSampling = true
        needsSample = false
        Task {
            let image = await sampler(view.target, rect)
            isSampling = false
            guard continuation != nil else { return }
            // Ô đánh dấu theo đúng pixel đã lấy mẫu; con trỏ đi tiếp thì lượt mẫu sau sẽ đuổi kịp.
            view.magnifier.update(pixel: px, image: image, sampleRect: rect)
            if needsSample { requestSample() }
        }
    }
}
