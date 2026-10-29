import AppKit
import ChupCore

/// Điều phối một lượt chụp: kiểm tra quyền → chụp/chọn → xuất ảnh → lưu lịch sử.
@MainActor
final class CaptureCoordinator {
    enum Mode { case region, window, fullScreen }

    private let prefs: Preferences
    private let engine: CaptureEngine
    private let output: OutputService
    private let history: HistoryStore?
    let selection = SelectionController()
    private var isCapturing = false

    /// Gọi khi chưa có quyền Ghi màn hình (Hướng dẫn lần đầu sẽ thay thế ở Nhiệm vụ 17).
    var onNeedsPermission: (() -> Void)?
    /// Gọi sau mỗi lượt chụp thành công (Overlay ảnh thu nhỏ dùng ở Nhiệm vụ 13).
    var onCaptured: ((CGImage, HistoryItem?, OutputResult) -> Void)?

    init(prefs: Preferences, engine: CaptureEngine, output: OutputService, history: HistoryStore?) {
        self.prefs = prefs
        self.engine = engine
        self.output = output
        self.history = history
    }

    func start(_ mode: Mode, delay: Duration = .zero) async {
        // Đang có một lượt chụp thì bỏ qua lần gọi mới.
        guard !isCapturing else { return }
        isCapturing = true
        defer { isCapturing = false }

        guard CGPreflightScreenCaptureAccess() else {
            onNeedsPermission?()
            return
        }
        do {
            if delay > .zero { try await Task.sleep(for: delay) }
            let image: CGImage?
            switch mode {
            case .fullScreen: image = try await engine.captureDisplay(containing: NSEvent.mouseLocation)
            case .region: image = try await select(startInWindowMode: false)
            case .window: image = try await select(startInWindowMode: true)
            }
            guard let image else { return }
            await finish(image)
        } catch is CancellationError {
            return
        } catch {
            showError("Không chụp được", error)
        }
    }

    /// Trả `nil` khi người dùng huỷ.
    private func select(startInWindowMode: Bool) async throws -> CGImage? {
        // Chế độ đóng băng: chụp màn hình trước, rồi mới lấy danh sách cửa sổ.
        let targets = try await engine.displayTargets(freeze: prefs.freezeScreen)
        let windows = try await WindowCatalog.windows()
        let engine = self.engine
        selftest("selection start")
        let result = await selection.run(targets: targets, windows: windows, startInWindowMode: startInWindowMode,
                                         sampler: { target, rect in try? await engine.sample(target, pixelRect: rect) })
        selftest("selection result \(result)")
        switch result {
        case let .region(target, pixelRect):
            // Chế độ sống: chụp ngay sau khi thả chuột; lớp phủ của Chụp bị loại khỏi ảnh.
            if let frozen = target.frozenImage { return frozen.cropping(to: pixelRect) }
            // orderOut chỉ xin WindowServer gỡ lớp phủ; chờ vài khung hình để nó thật sự biến mất.
            try await Task.sleep(for: .milliseconds(80))
            return try await engine.captureDisplay(target.displayID).cropping(to: pixelRect)
        case let .window(window):
            try await Task.sleep(for: .milliseconds(80))
            return try await engine.captureWindow(window, shadow: prefs.windowShadow)
        case .cancelled:
            return nil
        }
    }

    private func finish(_ image: CGImage) async {
        let result = await output.deliver(image)
        if let error = result.error {
            showError("Không lưu được file ảnh", error)
        }
        let item = try? await history?.add(image: image, exportedURL: result.fileURL)
        onCaptured?(image, item, result)
    }

    private func showError(_ title: String, _ error: Error) {
        selftest("error \(title): \(error)")
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        NSApp.activate()
        alert.runModal()
    }
}
