import AppKit
import OSLog
import ScreenCaptureKit

let captureLog = Logger(subsystem: "com.nguyenvanhieu.Chup", category: "capture")

#if DEBUG
/// Ghi log tự kiểm thử ra tmp/selftest.log trong container (chỉ bản Debug).
func selftest(_ message: String) {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("selftest.log")
    let line = Data("\(Date().timeIntervalSince1970) \(message)\n".utf8)
    if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line); try? h.close() }
    else { try? line.write(to: url) }
}
#else
@inline(__always) func selftest(_ message: @autoclosure () -> String) {}
#endif

enum CaptureError: LocalizedError {
    case noPermission, displayNotFound, windowNotFound

    var errorDescription: String? {
        switch self {
        case .noPermission: "Framewise chưa có quyền Ghi màn hình."
        case .displayNotFound: "Không tìm thấy màn hình cần chụp."
        case .windowNotFound: "Cửa sổ đã đóng trước khi kịp chụp."
        }
    }
}

/// Chụp ảnh tĩnh bằng ScreenCaptureKit. Không bao giờ kèm con trỏ chuột và
/// luôn loại trừ mọi cửa sổ của chính Framewise (kể cả lớp phủ đang hiện).
@MainActor
final class CaptureEngine {
    /// Các màn hình cho một lượt chọn; chụp sẵn ảnh đóng băng khi `freeze`.
    func displayTargets(freeze: Bool) async throws -> [DisplayTarget] {
        let content = freeze ? try await shareableContent() : nil
        if !freeze { guard CGPreflightScreenCaptureAccess() else { throw CaptureError.noPermission } }
        var result: [DisplayTarget] = []
        for screen in NSScreen.screens {
            guard let id = screen.displayID else { continue }
            var image: CGImage?
            if let content {
                guard let display = content.displays.first(where: { $0.displayID == id }) else { continue }
                image = try await capture(display: display, scale: screen.backingScaleFactor, content: content)
            }
            result.append(DisplayTarget(displayID: id, frame: screen.frame, scale: screen.backingScaleFactor, frozenImage: image))
        }
        return result
    }

    /// Chụp màn hình đang chứa điểm (toạ độ Cocoa toàn cục, ví dụ vị trí con trỏ).
    func captureDisplay(containing point: NSPoint) async throws -> CGImage {
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) ?? NSScreen.main,
              let id = screen.displayID else { throw CaptureError.displayNotFound }
        return try await captureDisplay(id)
    }

    /// Chụp toàn bộ một màn hình ở độ phân giải pixel thật.
    func captureDisplay(_ id: CGDirectDisplayID) async throws -> CGImage {
        let content = try await shareableContent()
        guard let screen = NSScreen.screens.first(where: { $0.displayID == id }),
              let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.displayNotFound }
        return try await capture(display: display, scale: screen.backingScaleFactor, content: content)
    }

    /// Chụp một vùng của màn hình. `rect` theo điểm, gốc trên-trái của màn hình đó; ảnh ra ở độ phân giải pixel.
    /// Vẫn loại trừ mọi cửa sổ của Framewise, nên chụp dưới khung dịch đang hiện được.
    func captureRegion(_ rect: CGRect, display id: CGDirectDisplayID) async throws -> CGImage {
        let (filter, scale) = try await regionFilter(display: id)
        return try await captureRegion(rect, filter: filter, scale: scale)
    }

    /// Bộ lọc dùng lại cho nhiều lần chụp vùng (khung ghim): loại trừ cả Framewise nên cửa sổ mở sau
    /// (ô chữ gốc) cũng không lọt vào ảnh. Lấy danh sách cửa sổ tốn thời gian, nên chỉ làm khi cần.
    /// `keeping`: cửa sổ của Framewise vẫn phải hiện trong ảnh (ví dụ vòng cú bấm khi quay).
    func regionFilter(display id: CGDirectDisplayID, keeping: Set<CGWindowID> = []) async throws -> (SCContentFilter, CGFloat) {
        let content = try await shareableContent()
        guard let screen = NSScreen.screens.first(where: { $0.displayID == id }),
              let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.displayNotFound }
        let pid = ProcessInfo.processInfo.processIdentifier
        guard let app = content.applications.first(where: { $0.processID == pid }) else {
            return (filter(display, content), screen.backingScaleFactor)
        }
        var kept = keeping
        #if DEBUG
        kept.formUnion(Self.selftestVisibleWindows)
        #endif
        let excepting = content.windows.filter { kept.contains($0.windowID) }
        return (SCContentFilter(display: display, excludingApplications: [app], exceptingWindows: excepting), screen.backingScaleFactor)
    }

    func captureRegion(_ rect: CGRect, filter: SCContentFilter, scale: CGFloat) async throws -> CGImage {
        let config = SCStreamConfiguration()
        config.sourceRect = rect
        config.width = Int((rect.width * scale).rounded())
        config.height = Int((rect.height * scale).rounded())
        config.showsCursor = false
        config.captureResolution = .best
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    func captureWindow(_ window: SCWindow, shadow: Bool) async throws -> CGImage {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        config.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        config.showsCursor = false
        config.captureResolution = .best
        config.ignoreShadowsSingleWindow = !shadow
        config.shouldBeOpaque = false
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    private func shareableContent() async throws -> SCShareableContent {
        guard CGPreflightScreenCaptureAccess() else { throw CaptureError.noPermission }
        return try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    }

    /// Loại trừ mọi cửa sổ của Framewise (lớp phủ, kính lúp, menu) theo số hiệu cửa sổ của chính tiến trình,
    /// không phụ thuộc vào việc ScreenCaptureKit có liệt kê app trong `applications` hay không.
    private func filter(_ display: SCDisplay, _ content: SCShareableContent) -> SCContentFilter {
        let ownIDs = Set(NSApp.windows.compactMap { CGWindowID(exactly: $0.windowNumber) })   // cửa sổ chưa hiện có số âm
        let pid = ProcessInfo.processInfo.processIdentifier
        var own = content.windows.filter { ownIDs.contains($0.windowID) || $0.owningApplication?.processID == pid }
        #if DEBUG
        // Tự kiểm thử khung ghim: cửa sổ mẫu của Framewise phải chụp được như cửa sổ của app khác.
        own.removeAll { Self.selftestVisibleWindows.contains($0.windowID) }
        #endif
        captureLog.debug("loại trừ \(own.count) cửa sổ của Framewise (đang mở \(ownIDs.count))")
        return SCContentFilter(display: display, excludingWindows: own)
    }

    #if DEBUG
    static var selftestVisibleWindows: Set<CGWindowID> = []
    #endif

    private func capture(display: SCDisplay, scale: CGFloat, content: SCShareableContent) async throws -> CGImage {
        let config = SCStreamConfiguration()
        config.width = Int(CGFloat(display.width) * scale)
        config.height = Int(CGFloat(display.height) * scale)
        config.showsCursor = false
        config.captureResolution = .best
        return try await SCScreenshotManager.captureImage(contentFilter: filter(display, content), configuration: config)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
