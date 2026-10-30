#if DEBUG
import AppKit
import Translation

/// Nhiệm vụ C1: kiểm tra panel nổi không kích hoạt dịch được, hiện được hộp thoại tải gói,
/// và chụp vùng nhỏ loại trừ được panel. Xoá sau khi có `LensWindow` thật.
@MainActor
enum LensProbe {
    private static var panel: NSPanel?
    private static var host: TranslationHost?

    static func run(engine: CaptureEngine) async {
        let env = ProcessInfo.processInfo.environment
        guard let screen = NSScreen.main, let displayID = screen.displayID else { return }
        let frame = CGRect(x: screen.frame.minX + 200, y: screen.frame.maxY - 420, width: 400, height: 200)

        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = NSColor.systemPink.withAlphaComponent(0.85)
        panel.hasShadow = false
        let label = NSTextField(labelWithString: "LENS PROBE")
        label.font = .boldSystemFont(ofSize: 32)
        label.frame = CGRect(x: 20, y: 80, width: 360, height: 40)
        panel.contentView?.addSubview(label)
        let host = TranslationHost()
        panel.contentView?.addSubview(host.view)
        panel.orderFrontRegardless()
        self.panel = panel
        self.host = host
        selftest("[lens-probe] panel \(frame) key=\(panel.isKeyWindow) active=\(NSApp.isActive)")

        // 1. Trạng thái các cặp, không tải gì.
        let availability = LanguageAvailability()
        for pair in ["en:vi", "en:ko", "en:ja", "ja:vi", "zh-Hans:vi"] {
            let p = pair.split(separator: ":").map(String.init)
            let status = await availability.status(from: Locale.Language(identifier: p[0]), to: Locale.Language(identifier: p[1]))
            selftest("[lens-probe] \(pair) \(status)")
        }

        // 2. Chụp vùng chồng lên panel (toạ độ điểm, gốc trên-trái của màn hình).
        try? await Task.sleep(for: .milliseconds(300))
        let local = CGRect(x: frame.minX - screen.frame.minX - 50, y: screen.frame.maxY - frame.maxY - 50,
                           width: frame.width + 100, height: frame.height + 100)
        do {
            let start = Date()
            let image = try await engine.captureRegion(local, display: displayID)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("lens-probe.png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, image, nil)
                CGImageDestinationFinalize(dest)
            }
            selftest("[lens-probe] chụp vùng \(image.width)x\(image.height) trong \(ms) ms → \(url.path)")
        } catch {
            selftest("[lens-probe] chụp vùng lỗi: \(error)")
        }

        // 3. Dịch từ panel. CHUP_PROBE_PAIR=en:ko để thử hộp thoại tải gói (hỏi người dùng trước).
        let p = (env["CHUP_PROBE_PAIR"] ?? "en:vi").split(separator: ":").map(String.init)
        selftest("[lens-probe] dịch \(p[0]) → \(p[1])…")
        do {
            let out = try await host.translate(["Unsaved changes", "Shadow quality: High"],
                                               from: Locale.Language(identifier: p[0]), to: Locale.Language(identifier: p[1]))
            selftest("[lens-probe] kết quả \(out)")
        } catch {
            selftest("[lens-probe] dịch lỗi: \(error)")
        }
        selftest("[lens-probe] XONG")
    }
}
#endif
