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
            await deliver(image)
        } catch is CancellationError {
            return
        } catch {
            showError("Không chụp được", error)
        }
    }

    /// Chọn một vùng cho dịch trực tiếp: không xuất ảnh, không lưu lịch sử.
    /// Trả `nil` khi huỷ, thiếu quyền (đã gọi `onNeedsPermission`), vùng nhỏ hơn 8×8 điểm hoặc lỗi (đã báo).
    func selectRegion() async -> RegionCapture? {
        guard let (target, pixelRect) = await selectArea(minPoints: 8, freeze: prefs.freezeScreen) else { return nil }
        do {
            let image: CGImage?
            if let frozen = target.frozenImage {
                image = frozen.cropping(to: pixelRect)
            } else {
                try await Task.sleep(for: .milliseconds(80))
                image = try await engine.captureDisplay(target.displayID).cropping(to: pixelRect)
            }
            guard let image else { return nil }
            return RegionCapture(target: target, pixelRect: pixelRect, image: image)
        } catch is CancellationError {
            return nil
        } catch {
            showError("Không chụp được", error)
            return nil
        }
    }

    /// Chỉ chọn vùng (không chụp), dùng cho quay vùng. `nil` khi huỷ, thiếu quyền, vùng nhỏ hơn `minPoints` hoặc lỗi.
    func selectArea(minPoints: CGFloat, freeze: Bool) async -> (DisplayTarget, CGRect)? {
        guard !isCapturing else { return nil }
        isCapturing = true
        defer { isCapturing = false }
        guard CGPreflightScreenCaptureAccess() else {
            onNeedsPermission?()
            return nil
        }
        do {
            let targets = try await engine.displayTargets(freeze: freeze)
            let result = await selection.run(targets: targets, windows: [], startInWindowMode: false, allowsWindowMode: false)
            guard case let .region(target, pixelRect) = result,
                  pixelRect.width >= minPoints * target.scale, pixelRect.height >= minPoints * target.scale else { return nil }
            return (target, pixelRect)
        } catch {
            showError("Không chụp được", error)
            return nil
        }
    }

    /// Trả `nil` khi người dùng huỷ.
    private func select(startInWindowMode: Bool) async throws -> CGImage? {
        // Chế độ đóng băng: chụp màn hình trước, rồi mới lấy danh sách cửa sổ.
        let targets = try await engine.displayTargets(freeze: prefs.freezeScreen)
        let windows = try await WindowCatalog.windows()
        selftest("selection start")
        let result = await selection.run(targets: targets, windows: windows, startInWindowMode: startInWindowMode)
        selftest("selection result \(result)")
        switch result {
        case let .region(target, pixelRect):
            // Chế độ sống: chụp ngay sau khi thả chuột; lớp phủ của Framewise bị loại khỏi ảnh.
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

    /// Xuất ảnh (lưu, copy, âm thanh), thêm vào lịch sử rồi báo `onCaptured`. Chụp cuộn cũng đi đường này.
    func deliver(_ image: CGImage) async {
        let result = await output.deliver(image)
        if let error = result.error {
            showError("Không lưu được file ảnh", error)
        }
        let item = try? await history?.add(image: image, exportedURL: result.fileURL)
        onCaptured?(image, item, result)
    }

    func showError(_ title: String, _ error: Error) {
        selftest("error \(title): \(error)")
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        NSApp.activate()
        alert.runModal()
    }
}

/// Một vùng đã chọn: màn hình, khung theo pixel (gốc trên-trái của màn hình) và ảnh vùng đó.
struct RegionCapture: @unchecked Sendable {
    let target: DisplayTarget
    let pixelRect: CGRect
    let image: CGImage

    /// Khung theo điểm, toạ độ Cocoa toàn cục.
    var cocoaFrame: CGRect { target.cocoaFrame(ofPixels: pixelRect) }

    /// Khung theo điểm, gốc trên-trái của màn hình (cho `CaptureEngine.captureRegion`).
    var displayRect: CGRect { target.pointRect(ofPixels: pixelRect) }
}
