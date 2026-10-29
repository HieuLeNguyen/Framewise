import AppKit
import ChupCore
import ScreenCaptureKit

/// Một cửa sổ có thể chụp, kèm khung theo toạ độ Cocoa toàn cục.
struct CatalogWindow {
    let window: SCWindow
    let cocoaFrame: CGRect
}

/// Danh sách cửa sổ thường đang hiện trên màn hình, xếp từ trên xuống dưới.
@MainActor
enum WindowCatalog {
    static func windows() async throws -> [CatalogWindow] {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let ownBundle = Bundle.main.bundleIdentifier
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        // SCShareableContent không đảm bảo thứ tự lớp; CGWindowList trả từ trên xuống dưới.
        let order = frontToBackOrder()
        return content.windows
            .filter { w in
                w.isOnScreen && w.windowLayer == 0 && !w.frame.isEmpty
                    && w.owningApplication?.bundleIdentifier != ownBundle
            }
            .sorted { (order[$0.windowID] ?? .max) < (order[$1.windowID] ?? .max) }
            .map { CatalogWindow(window: $0, cocoaFrame: Geometry.cocoaRect(fromCG: $0.frame, primaryScreenHeight: primaryHeight)) }
    }

    private static func frontToBackOrder() -> [CGWindowID: Int] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[CFString: Any]] ?? []
        var order: [CGWindowID: Int] = [:]
        for (i, info) in list.enumerated() {
            if let id = info[kCGWindowNumber] as? CGWindowID { order[id] = i }
        }
        return order
    }
}
