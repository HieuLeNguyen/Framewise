import AppKit
import ChupCore

/// Điều phối một lượt chụp trang dài: chọn vùng → viền và panel → người dùng tự cuộn, Framewise ghép từng khung
/// → Xong thì ảnh dài đi qua đường chụp thường (lưu, copy, lịch sử, chồng thẻ).
@MainActor
final class ScrollCaptureController {
    /// Vùng chụp: màn hình, khung theo điểm gốc trên-trái màn hình, khung Cocoa toàn cục.
    struct Area {
        var displayID: CGDirectDisplayID
        var rect: CGRect
        var cocoaFrame: CGRect
    }

    private struct Failure: LocalizedError {
        var errorDescription: String?
    }

    private enum State { case idle, selecting, capturing, finishing }

    private let coordinator: CaptureCoordinator
    private let engine = CaptureEngine()
    private var state = State.idle
    private var source: ScrollFrameSource?
    private var processor: ScrollProcessor?
    private var border: ScrollBorderWindow?
    private var panel: ScrollControlPanel?
    private let model = ScrollPanelModel()
    private var screenObserver: NSObjectProtocol?
    private var statusTimer: Timer?
    private var lastAppended = Date.distantPast
    private var lastNoMatch = Date.distantPast
    /// Đầu chuỗi khung không khớp liên tiếp; `nil` khi khung gần nhất khớp được với mốc.
    private var noMatchSince: Date?
    private var counts: [String: Int] = [:]
    private var millis: [Double] = []

    #if DEBUG
    /// Tự kiểm thử: nhận ảnh đã ghép thay vì giao cho đường chụp thường.
    var selftestImage: ((CGImage?) -> Void)?
    var selftestPanel: ScrollControlPanel? { panel }
    #endif

    init(coordinator: CaptureCoordinator) {
        self.coordinator = coordinator
    }

    /// Đang chọn vùng, đang chụp hoặc đang kết thúc.
    var isActive: Bool { if case .idle = state { false } else { true } }

    func start() {
        guard case .idle = state else { return }
        state = .selecting
        Task {
            guard let (target, pixelRect) = await coordinator.selectArea(minPoints: 64, freeze: false) else {
                state = .idle
                return
            }
            await begin(Area(displayID: target.displayID, rect: target.pointRect(ofPixels: pixelRect),
                             cocoaFrame: target.cocoaFrame(ofPixels: pixelRect)))
        }
    }

    /// Bắt đầu chụp một vùng đã biết (tự kiểm thử gọi thẳng).
    func begin(_ area: Area) async {
        state = .capturing
        counts = [:]
        millis = []
        lastAppended = .distantPast
        lastNoMatch = .distantPast
        noMatchSince = nil
        model.status = .start
        model.preview = nil
        model.pixelWidth = 0
        model.pixelHeight = 0

        let border = ScrollBorderWindow(around: area.cocoaFrame)
        border.show()
        self.border = border
        let screen = NSScreen.screens.first { $0.frame.intersects(area.cocoaFrame) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? area.cocoaFrame
        model.previewHeight = max(120, min(area.cocoaFrame.height, visible.height) - 110)
        let panel = ScrollControlPanel(model: model)
        panel.onDone = { [weak self] in Task { await self?.finish() } }
        panel.onCancel = { [weak self] in Task { await self?.cancel() } }
        panel.place(beside: area.cocoaFrame, in: visible)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel

        let processor = ScrollProcessor()
        let source = ScrollFrameSource()
        source.onFrame = { [weak self] buffer in
            let update = processor.process(buffer)
            Task { @MainActor in self?.apply(update) }
        }
        source.onFailure = { [weak self] error in
            Task { @MainActor in await self?.finish(failure: error) }
        }
        self.processor = processor
        self.source = source
        do {
            _ = try await source.start(display: area.displayID, rect: area.rect, engine: engine)
        } catch {
            tearDown()
            state = .idle
            coordinator.showError("Không chụp được", error)
            return
        }
        statusTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshStatus() }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                _ = Task { await self?.finish(failure: Failure(errorDescription: "Cấu hình màn hình vừa thay đổi.")) }
            }
        }
        selftest("scroll: bắt đầu \(area.rect)")
    }

    /// Kết thúc và giao ảnh đã ghép. `failure`: luồng hỏng giữa chừng, vẫn giao phần đã có rồi báo.
    func finish(failure: Error? = nil) async {
        guard case .capturing = state else { return }
        await complete(failure: failure, limit: false)
    }

    func cancel() async {
        guard case .capturing = state else { return }
        state = .finishing
        await source?.stop()
        tearDown()
        state = .idle
        selftest("scroll: huỷ")
    }

    private func complete(failure: Error?, limit: Bool) async {
        state = .finishing
        model.status = limit ? .limit : .saving
        await source?.stop()
        let image: CGImage?
        if let processor, let source {
            image = await withCheckedContinuation { c in
                source.queue.async { c.resume(returning: processor.compose()) }
            }
        } else {
            image = nil
        }
        if limit { try? await Task.sleep(for: .milliseconds(900)) }
        let average = millis.isEmpty ? 0 : millis.reduce(0, +) / Double(millis.count)
        selftest("scroll: xong \(processor?.frameCount ?? 0) khung \(counts.sorted { $0.key < $1.key }) "
                 + "trung bình \(String(format: "%.1f", average)) ms, ảnh \(image.map { "\($0.width)×\($0.height)" } ?? "không có")")
        tearDown()
        state = .idle
        #if DEBUG
        if let selftestImage {
            selftestImage(image)
            return
        }
        #endif
        if let image { await coordinator.deliver(image) }
        if let failure { coordinator.showError("Chụp cuộn bị dừng", failure) }
    }

    private func apply(_ update: ScrollProcessor.Update) {
        guard case .capturing = state else { return }
        counts[Self.name(update.step), default: 0] += 1
        millis.append(update.millis)
        model.pixelWidth = update.width
        model.pixelHeight = update.height
        if let preview = update.preview { model.preview = preview }
        switch update.step {
        case .appended:
            lastAppended = Date()
            noMatchSince = nil
        case .unchanged, .scrolledBack:
            noMatchSince = nil
        case .noMatch:
            if counts["noMatch", default: 0] <= 40 { selftest("scroll: không khớp — \(update.diagnostics)") }
            lastNoMatch = Date()
            if noMatchSince == nil { noMatchSince = lastNoMatch }
        case .limitReached:
            Task { await complete(failure: nil, limit: true) }
            return
        default: break
        }
        refreshStatus()
    }

    /// "Cuộn chậm lại" giữ 1,5 giây sau lần không khớp cuối; không khớp liên tục quá 1,2 giây nghĩa là nội dung
    /// đã đi quá xa chỗ ghép cuối, phải cuộn lên lại. "Đang ghép…" 0,8 giây sau lần nối cuối.
    /// Màn hình đứng yên thì không có khung mới, nên đồng hồ cũng gọi hàm này.
    private func refreshStatus() {
        guard case .capturing = state else { return }
        let now = Date()
        let old = model.status
        defer { if model.status != old { selftest("scroll: \(model.statusText)") } }
        if now.timeIntervalSince(lastNoMatch) < 1.5 {
            model.status = noMatchSince.map { now.timeIntervalSince($0) > 1.2 } == true ? .lost : .slowDown
        } else {
            model.status = now.timeIntervalSince(lastAppended) < 0.8 ? .stitching : .start
        }
    }

    private func tearDown() {
        statusTimer?.invalidate()
        statusTimer = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        border?.close()
        border = nil
        panel?.orderOut(nil)
        panel = nil
        source = nil
        processor = nil
    }

    private static func name(_ step: StitchStep) -> String {
        switch step {
        case .first: "first"
        case .unchanged: "unchanged"
        case .scrolledBack: "back"
        case .noMatch: "noMatch"
        case .limitReached: "limit"
        case .appended: "appended"
        }
    }
}
