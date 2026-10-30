import AppKit
import ChupCore

/// Dịch trực tiếp trên màn hình (⌘⇧2): chọn vùng → khung dịch đè tại chỗ. Một khung tại một thời điểm.
@MainActor
final class LensController {
    private let coordinator: CaptureCoordinator
    private let prefs: Preferences
    /// Giữ suốt đời app: bộ đệm bản dịch dùng lại giữa các lần mở khung.
    private let host = TranslationHost()
    private lazy var pipeline = LensPipeline(host: host)

    private(set) var model: LensModel?
    private var region: RegionCapture?
    private var window: LensWindow?
    private var view: LensView?
    private var toolbar: LensToolbarPanel?
    private var closeButton: LensCloseButtonPanel?
    private var task: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var copiedTask: Task<Void, Never>?
    private let tip = LensTipPanel()
    private var poll: Timer?
    private var optionDown = false
    private let watcher = LensWatcher()
    private var detector = ChangeDetector()
    /// Cửa sổ 1×1 trong suốt chứa `TranslationHost`; luôn nằm trên màn hình sau lần dùng đầu để mô hình
    /// dịch nạp sẵn không bị huỷ giữa lúc chọn vùng và lúc mở khung.
    private lazy var hostWindow: NSPanel = {
        let w = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        w.contentView = NSView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        w.contentView?.addSubview(host.view)
        return w
    }()
    /// Ngôn ngữ nguồn lần trước, để nạp sẵn mô hình khi nhấn ⌘⇧2.
    private var lastSource = "en"

    init(coordinator: CaptureCoordinator, prefs: Preferences) {
        self.coordinator = coordinator
        self.prefs = prefs
    }

    /// ⌘⇧2: đóng khung đang có (kể cả khung ghim) rồi chọn vùng mới.
    func start() {
        close()
        prepare()
        Task {
            guard let region = await coordinator.selectRegion() else { return selftest("lens: huỷ") }
            open(region)
        }
    }

    /// Nạp sẵn mô hình dịch (cặp lần trước) trong lúc người dùng kéo chọn vùng.
    func prepare() {
        placeHost(at: NSEvent.mouseLocation)
        host.prepare(from: Locale.Language(identifier: lastSource), to: Locale.Language(identifier: prefs.translateTarget))
    }

    func open(_ region: RegionCapture) {
        close()
        selftest("lens: mở \(region.pixelRect) điểm \(region.cocoaFrame)")
        let model = LensModel()
        let frame = region.cocoaFrame
        let window = LensWindow(frame: frame)
        let view = LensView(frame: CGRect(origin: .zero, size: frame.size), model: model, scale: region.target.scale)
        view.onKey = { [weak self] in self?.handleKey($0) ?? false }
        window.contentView = view
        // Hộp thoại tải gói ngôn ngữ (nếu có) hiện gần khung.
        placeHost(at: CGPoint(x: frame.midX, y: frame.maxY - 1))

        let toolbar = LensToolbarPanel(model: model, actions: LensActions(
            copy: { [weak self] in self?.copy(original: false) },
            copyOriginal: { [weak self] in self?.copy(original: true) },
            togglePin: { [weak self] in self?.togglePin() },
            openLanguagePacks: { TranslateController.openLanguageSettings() }))

        self.model = model
        self.region = region
        self.window = window
        self.view = view
        self.toolbar = toolbar
        let closeButton = LensCloseButtonPanel { [weak self] in self?.close() }
        self.closeButton = closeButton
        window.orderFrontRegardless()
        window.makeKey()
        window.makeFirstResponder(view)
        layoutToolbar()
        toolbar.orderFrontRegardless()
        closeButton.place(at: frame)
        closeButton.orderFrontRegardless()
        watchForDismiss()
        observeModel()
        startPolling()

        retranslate(region.image)
    }

    /// Huỷ lượt dịch đang chạy, đợi nó kết thúc hẳn (TranslationHost chỉ chạy một lô) rồi dịch ảnh mới.
    private func retranslate(_ image: CGImage) {
        let previous = task
        previous?.cancel()
        task = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await translate(image)
        }
    }

    func close() {
        if window != nil { selftest("lens: đóng") }
        task?.cancel()
        task = nil
        copiedTask?.cancel()
        poll?.invalidate()
        poll = nil
        watcher.stop()
        optionDown = false
        tip.orderOut(nil)
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        window?.orderOut(nil)
        toolbar?.orderOut(nil)
        closeButton?.orderOut(nil)
        closeButton = nil
        window = nil
        view = nil
        toolbar = nil
        model = nil
        region = nil
    }

    // MARK: - Dịch

    private func translate(_ image: CGImage) async {
        guard let model else { return }
        let target = prefs.translateTarget
        selftest("lens: bắt đầu dịch")
        do {
            let out = try await pipeline.run(image, target: target, progress: { phase in
                model.phase = phase == .recognizing ? .recognizing : .translating
            }, partial: { [weak self] blocks in
                // Hiện dần: khối nào dịch xong hiện ngay.
                guard !Task.isCancelled, self?.model === model else { return }
                model.blocks = blocks
            })
            guard !Task.isCancelled, self.model === model else { return }
            if let source = out.source { lastSource = source }
            model.blocks = out.blocks
            model.message = out.message
            model.needsLanguagePack = out.needsLanguagePack
            model.pairName = LensModel.pairName(source: out.source, target: target)
            model.selection.clear()
            model.phase = .shown
            selftest("lens: \(out.blocks.count) khối, thông báo \(out.message ?? "-")")
            for b in out.blocks { selftest("lens:   \(b.original) → \(b.translated) @ \(b.rect)") }
        } catch {
            selftest("lens: dịch dừng \(error)")
        }
    }

    // MARK: - Thao tác

    func copy(original: Bool) {
        guard let model, !model.blocks.isEmpty else { return }
        let text = model.copyTargets.map { original ? $0.original : $0.translated }.joined(separator: "\n\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        model.copied = original ? "original" : "copy"
        copiedTask?.cancel()
        copiedTask = Task { [weak model] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            model?.copied = nil
        }
    }

    /// Ghim: khung bỏ qua chuột (bấm xuyên xuống app bên dưới), không nhận phím, tự dịch lại khi chữ trong vùng đổi.
    func togglePin() {
        guard let model, let window, let region else { return }
        model.pinned.toggle()
        model.selection.clear()
        model.hovered = nil
        window.ignoresMouseEvents = model.pinned
        window.allowsKey = !model.pinned
        if model.pinned {
            window.resignKey()
            detector = ChangeDetector()
            watcher.start(region, onFrame: { [weak self] in self?.frame($0) }, onFailure: { [weak self] in
                guard let self, let model = self.model else { return }
                model.message = "Không chụp được vùng này"
                model.pinned = false
                window.ignoresMouseEvents = false
                window.allowsKey = true
            })
            selftest("lens: ghim")
        } else {
            watcher.stop()
            window.makeKey()
            selftest("lens: bỏ ghim")
        }
    }

    /// Một ảnh mới của vùng ghim: đổi thì ẩn bản dịch cũ (thấy chữ thật), đứng yên lại thì dịch.
    private func frame(_ image: CGImage) {
        // `image` là ảnh theo dõi cỡ nhỏ; dịch dùng ảnh nét chụp lại khi đứng yên.
        guard let model, model.pinned else { return }
        switch detector.feed(BitmapSnapshot(image)) {
        case .same:
            break
        case .changed:
            task?.cancel()
            if !model.blocks.isEmpty { model.blocks = [] }
            model.message = nil
            selftest("lens: vùng đổi")
        case .settled:
            selftest("lens: vùng đứng yên, dịch lại")
            let previous = task
            previous?.cancel()
            task = Task { [weak self] in
                await previous?.value
                guard let self, !Task.isCancelled, let full = try? await self.watcher.captureFull(),
                      !Task.isCancelled else { return }
                await self.translate(full)
            }
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53:                                                  // Esc
            guard model?.pinned != true else { return false }
            close()
            return true
        case 8 where event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command:   // ⌘C
            copy(original: false)
            return true
        default:
            return false
        }
    }

    /// 20 lần/giây đọc phím ⌥ (không cần quyền Trợ năng; nhận cả khi app khác đang dùng bàn phím).
    /// Chỉ đổi trạng thái khi phím thật sự được nhấn hoặc thả.
    private func startPolling() {
        poll = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        guard let model else { return }
        let option = NSEvent.modifierFlags.contains(.option)
        if option != optionDown {
            optionDown = option
            model.showOriginal = option
        }
        // Khung ghim không nhận sự kiện chuột: tự tìm khối dưới con trỏ.
        if model.pinned, let window, let view {
            let m = NSEvent.mouseLocation
            let i = window.frame.contains(m) ? view.blockIndex(at: CGPoint(x: m.x - window.frame.minX, y: window.frame.maxY - m.y)) : nil
            if model.hovered != i { model.hovered = i }
        }
    }

    /// Ô chữ gốc: khi rê chuột lên một khối chưa chọn và không giữ ⌥.
    private func updateTip() {
        guard let model, let view, let window, let i = model.hovered, model.blocks.indices.contains(i),
              !model.selection.indices.contains(i), !model.showOriginal else { return tip.orderOut(nil) }
        let r = view.viewRect(i)
        let global = CGRect(x: window.frame.minX + r.minX, y: window.frame.maxY - r.maxY, width: r.width, height: r.height)
        tip.show(model.blocks[i].original, below: global)
    }

    // MARK: - Bố cục, đóng

    private func placeHost(at point: CGPoint) {
        hostWindow.setFrameOrigin(point)
        hostWindow.orderFrontRegardless()
    }

    /// Dưới khung, căn trái; thiếu chỗ thì phía trên; không được nữa thì trong khung, góc dưới-trái.
    private func layoutToolbar() {
        guard let toolbar, let window else { return }
        let size = toolbar.fittingSize
        let frame = window.frame
        let visible = NSScreen.screens.first { $0.frame.intersects(frame) }?.visibleFrame ?? frame
        var origin = CGPoint(x: frame.minX, y: frame.minY - 6 - size.height)
        if origin.y < visible.minY { origin.y = frame.maxY + 6 }
        if origin.y + size.height > visible.maxY { origin.y = frame.minY + 6; origin.x = frame.minX + 6 }
        origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
        toolbar.setFrame(CGRect(origin: origin, size: size), display: true)
    }

    /// Đổi cấu hình màn hình thì đóng (toạ độ không còn đúng). Bấm ra ngoài không đóng: lỡ chạm sang
    /// màn hình khác cũng không mất bản dịch; đóng bằng ✕, Esc (khi khung đang được chọn) hoặc ⌘⇧2.
    private func watchForDismiss() {
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                selftest("lens: đổi cấu hình màn hình")
                self?.close()
            }
        })
    }

    /// Vẽ lại khung và đặt lại thanh công cụ mỗi khi trạng thái đổi.
    private func observeModel() {
        guard let model else { return }
        withObservationTracking {
            _ = (model.blocks, model.selection.indices, model.pinned, model.showOriginal, model.hovered,
                 model.phase, model.message, model.copied, model.needsLanguagePack, model.pairName)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.model === model else { return }
                self.view?.needsDisplay = true
                self.layoutToolbar()
                self.updateTip()
                self.observeModel()
            }
        }
    }
}
