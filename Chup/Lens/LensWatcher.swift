import AppKit
import ScreenCaptureKit

/// Chụp lại vùng của khung ghim theo chu kỳ (đã loại trừ cửa sổ của Framewise nên không chụp phải chính khung dịch).
/// Ảnh theo dõi chụp nhỏ (rộng tối đa 320 px) cho nhẹ máy; ảnh để dịch chụp nét bằng `captureFull`.
@MainActor
final class LensWatcher {
    private let engine = CaptureEngine()
    private var task: Task<Void, Never>?
    private var region: RegionCapture?
    private var filter: (SCContentFilter, CGFloat)?
    private var filterDate = Date.distantPast

    /// `onFrame` nhận mỗi ảnh theo dõi; lỗi 3 lần liền thì dừng và gọi `onFailure`.
    func start(_ region: RegionCapture, interval: Duration = .milliseconds(500),
               onFrame: @escaping (CGImage) -> Void, onFailure: @escaping () -> Void) {
        stop()
        self.region = region
        let rect = region.displayRect
        let small = min(1, 320 / max(rect.width, 1))
        task = Task { [weak self] in
            var failures = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard let self, !Task.isCancelled else { return }
                do {
                    let image = try await self.capture(scale: small)
                    guard !Task.isCancelled else { return }
                    failures = 0
                    onFrame(image)
                } catch {
                    self.filter = nil
                    failures += 1
                    selftest("lens: chụp lại lỗi \(failures): \(error)")
                    if failures >= 3 { return onFailure() }
                }
            }
        }
    }

    /// Ảnh vùng ở độ phân giải pixel thật, để nhận chữ.
    func captureFull() async throws -> CGImage {
        try await capture(scale: nil)
    }

    func stop() {
        task?.cancel()
        task = nil
        region = nil
        filter = nil
    }

    /// `scale == nil`: theo màn hình (pixel thật).
    private func capture(scale: CGFloat?) async throws -> CGImage {
        guard let region else { throw CancellationError() }
        // Làm mới bộ lọc mỗi 5 giây (cửa sổ app khác mở/đóng) hoặc sau lỗi; lấy danh sách cửa sổ tốn thời gian.
        if filter == nil || Date().timeIntervalSince(filterDate) > 5 {
            filter = try await engine.regionFilter(display: region.target.displayID)
            filterDate = Date()
        }
        guard let filter else { throw CancellationError() }
        return try await engine.captureRegion(region.displayRect, filter: filter.0, scale: scale ?? filter.1)
    }
}
