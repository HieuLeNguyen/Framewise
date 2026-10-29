import AppKit
import ChupCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let prefs = Preferences()
    private var menuBar: MenuBarController?
    private var history: HistoryStore?
    private var coordinator: CaptureCoordinator?
    private var quickOverlay: QuickOverlayController?
    private let hotkeys = HotkeyService()
    private var purgeTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Chỉ một bản Chụp được giữ phím tắt; bản mở sau tự thoát.
        let myPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0.processIdentifier != myPID && !$0.isTerminated }
        selftest("instances: others=\(others.map(\.processIdentifier))")
        if !others.isEmpty {
            NSApp.terminate(nil)
            return
        }
        let historyDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("History", isDirectory: true)
        history = try? HistoryStore(directory: historyDir)

        let output = OutputService(prefs: prefs, folders: FolderAccess(prefs: prefs))
        let coordinator = CaptureCoordinator(prefs: prefs, engine: CaptureEngine(), output: output, history: history)
        coordinator.onNeedsPermission = { [weak self] in self?.askForScreenRecording() }
        let quickOverlay = QuickOverlayController(output: output, history: history)
        coordinator.onCaptured = { image, item, result in
            quickOverlay.show(image: image, item: item, result: result)
        }
        self.quickOverlay = quickOverlay
        self.coordinator = coordinator

        hotkeys.onAction = { [weak self] action in
            switch action {
            case .fullScreen: self?.capture(.fullScreen)
            case .region: self?.capture(.region)
            // Thanh công cụ ⌘⇧5 sẽ có ở Nhiệm vụ 15; tạm thời mở chọn vùng.
            case .toolbar: self?.capture(.region)
            }
        }
        let failed = hotkeys.start()

        menuBar = MenuBarController(hotkeysFailed: !failed.isEmpty) { [weak self] mode in
            self?.capture(mode)
        }

        purgeHistory()
        #if DEBUG
        // Tự kiểm thử: CHUP_SELFTEST=region|window mở thẳng chế độ chọn sau 1 giây (chỉ bản Debug).
        if let mode = ProcessInfo.processInfo.environment["CHUP_SELFTEST"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.capture(mode == "window" ? .window : .region)
            }
            // CHUP_SELFTEST_DRAG="x,y,dx,dy" (Cocoa toàn cục): tự kéo chọn vùng sau 2,5 giây.
            if let v = ProcessInfo.processInfo.environment["CHUP_SELFTEST_DRAG"]?.split(separator: ",").compactMap({ Double($0) }),
               v.count == 4 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                    self?.coordinator?.selection.selftestDrag(from: CGPoint(x: v[0], y: v[1]), to: CGPoint(x: v[0] + v[2], y: v[1] + v[3]))
                }
            }
        }
        #endif
        purgeTimer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.purgeHistory() }
        }
    }

    private func capture(_ mode: CaptureCoordinator.Mode) {
        guard let coordinator else { return }
        Task { await coordinator.start(mode) }
    }

    private func purgeHistory() {
        guard let history else { return }
        let policy = prefs.retention
        Task { try? await history.purge(policy: policy) }
    }

    /// Tạm thời cho tới khi có Hướng dẫn lần đầu (Nhiệm vụ 17).
    private func askForScreenRecording() {
        // Lần đầu: macOS hiện hộp thoại xin quyền. Các lần sau: trả false ngay.
        if CGRequestScreenCaptureAccess() { return }
        let alert = NSAlert()
        alert.messageText = "Chụp cần quyền Ghi màn hình"
        alert.informativeText = "Mở Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Ghi màn hình, bật Chụp, rồi mở lại Chụp."
        alert.addButton(withTitle: "Mở Cài đặt")
        alert.addButton(withTitle: "Để sau")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
