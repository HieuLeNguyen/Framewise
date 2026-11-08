import AppKit
import ChupCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let prefs = Preferences()
    private var menuBar: MenuBarController?
    private var history: HistoryStore?
    private var coordinator: CaptureCoordinator?
    private var quickOverlay: QuickOverlayController?
    private var editors: EditorCoordinator?
    private var settings: SettingsWindowController?
    private let hotkeys = HotkeyService()
    private var purgeTimer: Timer?
    private var lens: LensController?
    private var toolbar: CaptureToolbar?
    private var record: RecordController?
    private var scroll: ScrollCaptureController?
    /// Cửa sổ cắt đang mở, theo thẻ (mỗi clip một cửa sổ).
    private var trims: [UUID: TrimWindowController] = [:]
    private var shortcutGuide: ShortcutGuideWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Chỉ một bản Framewise được giữ phím tắt; bản mở sau tự thoát.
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

        let folders = FolderAccess(prefs: prefs)
        let output = OutputService(prefs: prefs, folders: folders)
        let settingsModel = SettingsModel(prefs: prefs, folders: folders, history: history)
        settingsModel.onRetentionChanged = { [weak self] in self?.purgeHistory() }
        settings = SettingsWindowController(model: settingsModel)
        let coordinator = CaptureCoordinator(prefs: prefs, engine: CaptureEngine(), output: output, history: history)
        coordinator.onNeedsPermission = { [weak self] in self?.askForScreenRecording() }
        let videoOutput = VideoOutput(prefs: prefs, folders: folders)
        let quickOverlay = QuickOverlayController(output: output, videos: videoOutput, history: history, prefs: prefs)
        let editors = history.map { EditorCoordinator(prefs: prefs, history: $0, output: output) }
        quickOverlay.onEdit = { id in Task { await editors?.open(id) } }
        quickOverlay.onTranslate = { id in Task { await editors?.open(id, translate: true) } }
        quickOverlay.onTrim = { [weak self] card in self?.openTrim(card, videos: videoOutput) }
        coordinator.onCaptured = { [prefs] image, item, result in
            let openEditor = prefs.afterCapture == .editor && item != nil && editors != nil
            switch prefs.afterCapture {
            case .editor where openEditor:
                break
            case .nothing:
                break
            default:
                quickOverlay.show(image: image, item: item, result: result)
            }
            guard let item, let editors else { return }
            Task {
                // Tự dịch: chỉ mở khi ảnh có chữ tiếng khác; lỗi thì im lặng.
                if prefs.autoTranslate, let lines = await Self.foreignText(in: image, target: prefs.translateTarget) {
                    await editors.open(item.id, translate: true, lines: lines)
                } else if openEditor {
                    await editors.open(item.id)
                }
            }
        }
        self.editors = editors
        self.quickOverlay = quickOverlay
        self.coordinator = coordinator
        let lens = LensController(coordinator: coordinator, prefs: prefs)
        self.lens = lens
        VideoOutput.cleanUpTemporary()
        let record = RecordController(coordinator: coordinator, prefs: prefs, output: videoOutput)
        record.onRecordingChanged = { [weak self] start in
            self?.menuBar?.setRecording(start)
            selftest("record: thanh menu \(start == nil ? "thường" : "đang quay")")
        }
        record.onFinished = { [prefs] clip, result in
            selftest("record: clip \(clip.url.lastPathComponent) \(String(format: "%.2f", clip.duration)) s lưu=\(clip.isSaved)")
            // "Sau khi chụp: không làm gì" vẫn hiện thẻ khi chưa lưu, để clip không mất.
            guard prefs.afterCapture != .nothing || !clip.isSaved else { return }
            Task { await quickOverlay.show(video: clip, result: result) }
        }
        self.record = record
        let scroll = ScrollCaptureController(coordinator: coordinator)
        self.scroll = scroll
        let toolbar = CaptureToolbar(prefs: prefs)
        toolbar.onPick = { [weak self] mode in self?.toolbarPicked(mode) }
        self.toolbar = toolbar

        hotkeys.onAction = { [weak self] action in
            switch action {
            case .fullScreen: self?.capture(.fullScreen)
            case .region: self?.capture(.region)
            case .toolbar: self?.toolbarKey()
            case .lens: if !(self?.scroll?.isActive ?? false) { self?.lens?.start() }
            }
        }
        let failed = hotkeys.start()

        menuBar = MenuBarController(hotkeysFailed: !failed.isEmpty) { [weak self] mode in
            self?.capture(mode)
        }
        menuBar?.onShowRecent = { Task { await quickOverlay.showRecent() } }
        menuBar?.onSettings = { [weak self] in self?.settings?.show() }
        menuBar?.onLens = { [weak self] in self?.lens?.start() }
        menuBar?.onScroll = { [weak self] in self?.startScroll() }
        menuBar?.onToolbar = { [weak self] in self?.toolbar?.show() }
        menuBar?.onStopRecording = { [weak self] in Task { await self?.record?.stop() } }
        let guide = ShortcutGuideWindowController()
        shortcutGuide = guide
        menuBar?.onShortcutGuide = { guide.show() }
        settingsModel.onShowShortcutGuide = { guide.show() }
        // Lần chạy đầu: hướng dẫn tắt phím chụp của macOS, không thì ⇧⌘3/4/5 vẫn mở công cụ của macOS
        if !prefs.shortcutGuideShown {
            prefs.shortcutGuideShown = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { guide.show() }
        }
        editors?.onOpenSettings = { [weak self] in self?.settings?.show() }

        purgeHistory()
        #if DEBUG
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "editor" {
            Task { await openSelftestEditor() }
        }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "settings" { settings?.show() }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "shortcut-guide" { shortcutGuide?.show() }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "translate" {
            Task { await openSelftestTranslate() }
        }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "stack" {
            Task { await openSelftestStack() }
        }
        // CHUP_SELFTEST=lens-select [CHUP_SELFTEST_DRAG=…]: mở chọn vùng dịch trực tiếp sau 1 giây.
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "lens-select" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.lens?.start() }
            if let v = ProcessInfo.processInfo.environment["CHUP_SELFTEST_DRAG"]?.split(separator: ",").compactMap({ Double($0) }),
               v.count == 4 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                    self?.coordinator?.selection.selftestDrag(from: CGPoint(x: v[0], y: v[1]), to: CGPoint(x: v[0] + v[2], y: v[1] + v[3]))
                }
            }
        }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "lens" {
            Task { await LensSelftest.run(lens) }
        }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "toolbar" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.toolbar?.show()
                selftest("toolbar: shown=\(self?.toolbar?.isShown ?? false) key=\(NSApp.keyWindow is CaptureToolbarPanel)")
            }
        }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "scroll" {
            Task { await ScrollSelftest.run(scroll) }
        }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "scroll-text" {
            Task { await ScrollSelftest.runText(scroll) }
        }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "scroll-region" {
            Task { await ScrollSelftest.runRegion(scroll) }
        }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "record" {
            Task { await RecordSelftest.run(record, overlay: quickOverlay) }
        }
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST"] == "trim" {
            Task {
                await RecordSelftest.run(record, overlay: quickOverlay) { [weak self] card in
                    self?.openTrim(card, videos: videoOutput)
                }
            }
        }
        // Tự kiểm thử: CHUP_SELFTEST=region|window mở thẳng chế độ chọn sau 1 giây (chỉ bản Debug).
        if let mode = ProcessInfo.processInfo.environment["CHUP_SELFTEST"], !["editor", "stack", "settings", "translate", "lens", "lens-select", "record", "trim", "toolbar", "scroll", "scroll-region", "scroll-text"].contains(mode) {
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

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let recording = record?.isRecording ?? false
        let unsaved = editors?.hasUnsavedChanges ?? false
        guard recording || unsaved else { return .terminateNow }
        Task {
            // Đang quay thì dừng và lưu trước khi thoát.
            if recording { await record?.stop() }
            let ok = unsaved ? await editors?.confirmQuit() ?? true : true
            NSApp.reply(toApplicationShouldTerminate: ok)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        VideoOutput.cleanUpTemporary()
    }

    #if DEBUG
    /// Ảnh mẫu khác màu vào chồng thẻ; CHUP_SELFTEST_STACK=expand|hover để xoè hoặc giả lập rê chuột.
    /// CHUP_SELFTEST_STACK_COUNT (mặc định 5) — từ ảnh thứ 6 xen kẽ ảnh dọc (điện thoại) và ảnh rất rộng.
    /// CHUP_SELFTEST_POSITION=topLeft|…: vị trí chồng thẻ, không ghi vào Cài đặt.
    private func openSelftestStack() async {
        guard let quickOverlay else { return }
        let env = ProcessInfo.processInfo.environment
        if let p = env["CHUP_SELFTEST_POSITION"].flatMap(OverlayPosition.init(rawValue:)) { quickOverlay.selftestPosition = p }
        let count = env["CHUP_SELFTEST_STACK_COUNT"].flatMap(Int.init) ?? 5
        for i in 0..<count {
            let size: (Int, Int) = i < 5 ? (1200, 750 + i * 60) : [(750, 1600), (2400, 600), (1440, 900)][i % 3]
            guard let ctx = CGContext(data: nil, width: size.0, height: size.1, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            let t = CGFloat(i % 10) / 10
            ctx.setFillColor(CGColor(srgbRed: t, green: 0.5, blue: 1 - t, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: size.0, height: size.1))
            let text = TextLayout.attributed("Ảnh \(i + 1)", fontSize: 200, color: CGColor(gray: 1, alpha: 1))
            ctx.textPosition = CGPoint(x: 80, y: 260)
            CTLineDraw(CTLineCreateWithAttributedString(text), ctx)
            guard let image = ctx.makeImage() else { continue }
            // Ảnh mẫu không cần vào lịch sử (đỡ rác lịch sử của người dùng).
            quickOverlay.show(image: image, item: nil, result: OutputResult(fileURL: nil, error: nil))
            try? await Task.sleep(for: .milliseconds(80))
        }
        switch ProcessInfo.processInfo.environment["CHUP_SELFTEST_STACK"] {
        case "expand": quickOverlay.selftestExpand()
        case "hover": quickOverlay.selftestHover(true)
        default: break
        }
    }

    /// Ảnh mẫu 1600×1000 (dải màu + chữ) thêm vào lịch sử rồi mở trình chỉnh sửa.
    private func openSelftestEditor() async {
        guard let history, let editors,
              let ctx = CGContext(data: nil, width: 1600, height: 1000, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        for i in 0..<16 {
            ctx.setFillColor(CGColor(srgbRed: CGFloat(i) / 16, green: 0.55, blue: 1 - CGFloat(i) / 16, alpha: 1))
            ctx.fill(CGRect(x: i * 100, y: 0, width: 100, height: 1000))
        }
        let text = TextLayout.attributed("Ảnh mẫu tự kiểm thử – email@vidu.vn", fontSize: 56, color: CGColor(gray: 1, alpha: 1))
        let line = CTLineCreateWithAttributedString(text)
        ctx.textPosition = CGPoint(x: 120, y: 480)
        CTLineDraw(line, ctx)
        guard let image = ctx.makeImage(), let item = try? await history.add(image: image, exportedURL: nil) else { return }
        await editors.open(item.id)
        if let script = ProcessInfo.processInfo.environment["CHUP_SELFTEST_EDITOR_SCRIPT"] {
            try? await Task.sleep(for: .milliseconds(500))
            editors.canvas(for: item.id)?.runSelftestScript(script)
        }
    }

    /// Ảnh mẫu kiểu hộp thoại tiếng Anh (tiêu đề, đoạn 2 dòng, 2 nút) → mở trình chỉnh sửa và dịch.
    /// CHUP_SELFTEST_TRANSLATE=original chuyển sang "Gốc" sau khi dịch.
    private func openSelftestTranslate() async {
        guard let history, let editors,
              let ctx = CGContext(data: nil, width: 1400, height: 760, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        // Gốc dưới-trái của CGContext: y lớn ở trên.
        ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.95, blue: 0.97, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 1400, height: 760))
        ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.32, blue: 0.75, alpha: 1)); ctx.fill(CGRect(x: 0, y: 620, width: 1400, height: 140))
        func text(_ s: String, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat, white: Bool = false) {
            ctx.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(TextLayout.attributed(s, fontSize: size, color: CGColor(gray: white ? 1 : 0.1, alpha: 1))), ctx)
        }
        text("Unsaved changes", 64, 80, 665, white: true)
        text("Do you want to save the changes you made to this", 40, 80, 500)
        text("document before closing the window?", 40, 80, 448)
        text("Your changes will be lost if you don't save them.", 32, 80, 330)
        ctx.setFillColor(CGColor(gray: 0.82, alpha: 1)); ctx.fill(CGRect(x: 80, y: 90, width: 260, height: 90))
        ctx.setFillColor(CGColor(srgbRed: 0.1, green: 0.5, blue: 0.25, alpha: 1)); ctx.fill(CGRect(x: 1000, y: 90, width: 320, height: 90))
        text("Cancel", 40, 150, 120)
        text("Save", 40, 1115, 120, white: true)
        guard let image = ctx.makeImage(), let item = try? await history.add(image: image, exportedURL: nil) else { return }
        await editors.open(item.id, translate: true)
        guard let mode = ProcessInfo.processInfo.environment["CHUP_SELFTEST_TRANSLATE"],
              let controller = editors.controller(for: item.id) else { return }
        while controller.translator.isBusy || !controller.translator.hasTranslation { try? await Task.sleep(for: .milliseconds(200)) }
        if mode == "original" { controller.translator.setShowTranslation(false) }
        // CHUP_SELFTEST_TRANSLATE=edit: sửa chữ dịch của nút Huỷ và chọn khối tiêu đề.
        if mode == "edit" { controller.canvas.runSelftestScript("E 200 625 Thôi open") }
    }
    #endif

    /// Dòng chữ của ảnh nếu có ít nhất 3 chữ cái và ngôn ngữ (độ tin ≥ 0,5) khác ngôn ngữ đích; không thì `nil`.
    private static func foreignText(in image: CGImage, target: String) async -> [RecognizedLine]? {
        guard let lines = try? await Task(priority: .utility, operation: { try await TextRecognizer.recognize(image) }).value
        else { return nil }
        let text = lines.map(\.text).joined(separator: "\n")
        guard text.unicodeScalars.filter(CharacterSet.letters.contains).count >= 3,
              let guess = Translator.detectLanguage(text), guess.confidence >= 0.5,
              !Translator.sameLanguage(guess.language, Locale.Language(identifier: target)) else { return nil }
        return lines
    }

    private func toolbarPicked(_ mode: ToolbarMode) {
        switch mode {
        case .region: capture(.region)
        case .window: capture(.window)
        case .screen: capture(.fullScreen)
        case .scroll: startScroll()
        case .recordRegion: record?.start(.region)
        case .recordScreen: record?.start(.screen)
        }
    }

    private func startScroll() {
        guard !(record?.isActive ?? false) else { return }
        scroll?.start()
    }

    @discardableResult
    func openTrim(_ card: CardModel, videos: VideoOutput) -> TrimWindowController? {
        if let open = trims[card.id] {
            open.present()
            return open
        }
        guard let clip = card.video else { return nil }
        let trim = TrimWindowController(clip: clip, videos: videos)
        trim.onSavedMP4 = { [weak card] newClip in
            card?.video = newClip
            card?.fileURL = newClip.url
        }
        trim.onClose = { [weak self] in self?.trims[card.id] = nil }
        trims[card.id] = trim
        trim.present()
        return trim
    }

    /// ⌘⇧5: đang chụp cuộn thì Xong; đang quay (hoặc đếm ngược) thì dừng; không thì mở/đóng thanh công cụ.
    private func toolbarKey() {
        if let scroll, scroll.isActive {
            Task { await scroll.finish() }
        } else if let record, record.isActive {
            Task { await record.stop() }
        } else {
            toolbar?.toggle()
        }
    }

    private func capture(_ mode: CaptureCoordinator.Mode) {
        guard let coordinator, !(scroll?.isActive ?? false) else { return }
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
        alert.messageText = "Framewise cần quyền Ghi màn hình"
        alert.informativeText = "Mở Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Ghi màn hình, bật Framewise, rồi mở lại Framewise."
        alert.addButton(withTitle: "Mở Cài đặt")
        alert.addButton(withTitle: "Để sau")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
