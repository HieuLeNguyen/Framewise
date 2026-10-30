import AppKit
import ChupCore

/// Dịch trực tiếp trên màn hình (⌘⇧2): chọn vùng → khung dịch đè tại chỗ. Một khung tại một thời điểm.
@MainActor
final class LensController {
    private let coordinator: CaptureCoordinator
    private let prefs: Preferences

    init(coordinator: CaptureCoordinator, prefs: Preferences) {
        self.coordinator = coordinator
        self.prefs = prefs
    }

    func start() {
        Task {
            guard let region = await coordinator.selectRegion() else { return selftest("lens: huỷ") }
            selftest("lens: vùng \(region.pixelRect) điểm \(region.cocoaFrame)")
        }
    }
}
