import AppKit
import ScreenCaptureKit

enum CaptureError: LocalizedError {
    case noPermission, displayNotFound, windowNotFound

    var errorDescription: String? {
        switch self {
        case .noPermission: "Chụp chưa có quyền Ghi màn hình."
        case .displayNotFound: "Không tìm thấy màn hình cần chụp."
        case .windowNotFound: "Cửa sổ đã đóng trước khi kịp chụp."
        }
    }
}

/// Chụp ảnh tĩnh bằng ScreenCaptureKit. Không bao giờ kèm con trỏ chuột.
@MainActor
final class CaptureEngine {
    /// Chụp mọi màn hình, loại cửa sổ của chính app.
    func snapshotAllDisplays() async throws -> [DisplaySnapshot] {
        let (content, ownWindows) = try await shareableContent()
        var result: [DisplaySnapshot] = []
        for screen in NSScreen.screens {
            guard let id = screen.displayID,
                  let display = content.displays.first(where: { $0.displayID == id }) else { continue }
            let image = try await capture(display: display, scale: screen.backingScaleFactor, excluding: ownWindows)
            result.append(DisplaySnapshot(displayID: id, image: image, frame: screen.frame, scale: screen.backingScaleFactor))
        }
        return result
    }

    /// Chụp màn hình đang chứa điểm (toạ độ Cocoa toàn cục, ví dụ vị trí con trỏ).
    func captureDisplay(containing point: NSPoint) async throws -> CGImage {
        let (content, ownWindows) = try await shareableContent()
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) ?? NSScreen.main,
              let id = screen.displayID,
              let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.displayNotFound }
        return try await capture(display: display, scale: screen.backingScaleFactor, excluding: ownWindows)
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

    private func shareableContent() async throws -> (SCShareableContent, [SCWindow]) {
        guard CGPreflightScreenCaptureAccess() else { throw CaptureError.noPermission }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let own = content.windows.filter { $0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier }
        return (content, own)
    }

    private func capture(display: SCDisplay, scale: CGFloat, excluding: [SCWindow]) async throws -> CGImage {
        let filter = SCContentFilter(display: display, excludingWindows: excluding)
        let config = SCStreamConfiguration()
        config.width = Int(CGFloat(display.width) * scale)
        config.height = Int(CGFloat(display.height) * scale)
        config.showsCursor = false
        config.captureResolution = .best
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
