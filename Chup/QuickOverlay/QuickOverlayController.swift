import AppKit
import ChupCore
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Chồng thẻ ảnh vừa chụp: một panel, thu gọn hoặc xoè thành cột, tự ẩn, kéo để đổi vị trí.
@MainActor
final class QuickOverlayController {
    private let output: OutputService
    private let videos: VideoOutput
    private let history: HistoryStore?
    private let prefs: Preferences
    private let model = StackModel()
    private var stack = OverlayStack<CardModel>(limit: 20)
    private let panel = QuickOverlayPanel()
    private var host: StackHostingView!
    private var screen: NSScreen?
    private var hideTask: Task<Void, Never>?
    private var outsideClickMonitor: Any?
    private var dragOffset: CGPoint?

    /// Bút chì trên thẻ.
    var onEdit: ((UUID) -> Void)?
    var onTranslate: ((UUID) -> Void)?
    /// Kéo cắt trên thẻ video.
    var onTrim: ((CardModel) -> Void)?

    init(output: OutputService, videos: VideoOutput, history: HistoryStore?, prefs: Preferences) {
        self.output = output
        self.videos = videos
        self.history = history
        self.prefs = prefs
        host = StackHostingView(rootView: StackView(model: model, cardActions: { [unowned self] in actions(for: $0) },
                                                    actions: stackActions()))
        host.sizingOptions = []
        host.onHover = { [weak self] p in self?.hover(at: p) }
        host.onEscape = { [weak self] in self?.collapse() }
        panel.contentView = host
    }

    // MARK: - Hiện

    func show(image: CGImage, item: HistoryItem?, result: OutputResult) {
        add(CardModel(image: image, item: item, fileURL: result.fileURL, saveError: result.error?.localizedDescription))
    }

    func show(video clip: VideoClip, result: OutputResult) async {
        guard let poster = await VideoExporter.poster(of: clip.url) else { return }
        add(CardModel(video: clip, poster: poster, saveError: result.error?.localizedDescription))
    }

    /// Dựng lại chồng từ tối đa 20 ảnh của 24 giờ qua trong lịch sử.
    func showRecent() async {
        guard let history else { return }
        let cutoff = Date().addingTimeInterval(-86_400)
        let recent = await history.items.filter { $0.createdAt >= cutoff }.prefix(20).reversed()
        stack.removeAll()
        for item in recent {
            let fileURL = item.exportedPath.map { URL(fileURLWithPath: $0) }
            let fileExists = fileURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            let url = fileExists ? fileURL! : await history.imageURL(for: item.id)
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            stack.push(CardModel(image: image, item: item, fileURL: fileExists ? fileURL : nil))
        }
        guard !stack.isEmpty else { return }
        pickScreen()
        refresh(animated: false)
        present()
    }

    var hasRecent: Bool { !stack.isEmpty }

    private func add(_ card: CardModel) {
        if stack.isEmpty || !panel.isVisible { stack.removeAll(); pickScreen() }
        stack.push(card)
        model.isExpanded = false
        refresh(animated: panel.isVisible)
        present()
    }

    private func pickScreen() {
        let mouse = NSEvent.mouseLocation
        screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    private func present() {
        // Đang mờ dần để ẩn mà có ảnh mới: huỷ việc ẩn (hàm hoàn tất kiểm tra alpha == 0).
        if panel.isVisible { panel.alphaValue = 1 }
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        }
        scheduleHide()
    }

    // MARK: - Bố cục

    private var visibleFrame: CGRect {
        let s = (screen.flatMap { s in NSScreen.screens.contains(s) ? s : nil }) ?? NSScreen.main
        return s?.visibleFrame ?? .zero
    }

    private func panelSize() -> CGSize {
        let p = StackLayout.padding
        if model.isExpanded {
            let content = model.grid.contentSize
            return CGSize(width: content.width + p * 2 + 12,
                          height: min(content.height, gridLimit.height) + StackLayout.header + 6 + p * 2)
        }
        guard let top = stack.top else { return .zero }
        let peeks = CGFloat(min(stack.count - 1, StackLayout.maxPeeks)) * StackLayout.peek
        return CGSize(width: top.cardSize.width + p * 2, height: top.cardSize.height + peeks + p * 2)
    }

    /// Lưới xoè chiếm tối đa 60 % màn hình mỗi chiều; nhiều ảnh hơn thì cuộn.
    private var gridLimit: CGSize {
        CGSize(width: visibleFrame.width * 0.6, height: visibleFrame.height * 0.6 - StackLayout.header)
    }

    private func refresh(animated: Bool) {
        model.cards = stack.items
        model.grid = StackGrid(count: stack.count, maxSize: gridLimit)
        model.position = position
        model.autoSave = prefs.autoSave
        guard !stack.isEmpty else { return hideNow() }
        let frame = position.frame(for: panelSize(), in: visibleFrame)
        if animated {
            NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().setFrame(frame, display: true) }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    // MARK: - Rê chuột, tự ẩn

    private func hover(at p: CGPoint?) {
        model.panelHovering = p != nil
        if let p {
            // Thu gọn thì rê ở đâu trên chồng cũng là thẻ trên cùng.
            model.hoveredID = model.isExpanded ? model.cardFrames.first { $0.value.contains(p) }?.key : model.top?.id
            hideTask?.cancel()
        } else {
            model.hoveredID = nil
            scheduleHide()
        }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        let seconds = prefs.overlayAutoHide
        guard seconds > 0, !model.isExpanded, !model.panelHovering else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.hideNow()
        }
    }

    private func hideNow() {
        hideTask?.cancel()
        stopOutsideMonitor()
        guard panel.isVisible else { stack.removeAll(); model.cards = []; return }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; panel.animator().alphaValue = 0 }) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.panel.alphaValue == 0 else { return }
                self.panel.orderOut(nil)
                self.stack.removeAll()
                self.model.cards = []
                self.model.isExpanded = false
            }
        }
    }

    // MARK: - Xoè / thu gọn / kéo

    private func stackActions() -> StackActions {
        StackActions(
            expand: { [weak self] in self?.expand() },
            collapse: { [weak self] in self?.collapse() },
            dragChanged: { [weak self] in self?.dragChanged() },
            dragEnded: { [weak self] in self?.dragEnded() }
        )
    }

    private func expand() {
        guard stack.count > 1 else { return }
        model.isExpanded = true
        hideTask?.cancel()
        refresh(animated: true)
        panel.makeKey()
        panel.makeFirstResponder(host)
        // Bấm ra ngoài thì gập lại (chỉ theo dõi chuột, không cần quyền Trợ năng).
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.collapse() }
        }
    }

    private func collapse() {
        guard model.isExpanded else { return }
        stopOutsideMonitor()
        model.isExpanded = false
        refresh(animated: true)
        panel.resignKey()
        scheduleHide()
    }

    private func stopOutsideMonitor() {
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }

    private func dragChanged() {
        let mouse = NSEvent.mouseLocation
        if dragOffset == nil { dragOffset = CGPoint(x: mouse.x - panel.frame.minX, y: mouse.y - panel.frame.minY) }
        guard let off = dragOffset else { return }
        panel.setFrameOrigin(CGPoint(x: mouse.x - off.x, y: mouse.y - off.y))
    }

    /// Thả: hít vào vị trí gần nhất trên màn hình đang thả và nhớ lại.
    private func dragEnded() {
        dragOffset = nil
        let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        screen = NSScreen.screens.first { $0.frame.contains(center) } ?? screen
        prefs.overlayPosition = OverlayPosition.nearest(to: center, size: panel.frame.size, in: visibleFrame)
        refresh(animated: true)
    }

    private var position: OverlayPosition {
        #if DEBUG
        if let selftestPosition { return selftestPosition }
        #endif
        return prefs.overlayPosition
    }

    #if DEBUG
    /// Tự kiểm thử ở một vị trí mà không ghi vào Cài đặt (bản Debug dùng chung cài đặt với bản thật).
    var selftestPosition: OverlayPosition?
    func selftestExpand() { expand() }
    func selftestHover(_ on: Bool) { hover(at: on ? CGPoint(x: 40, y: 40) : nil) }
    func selftestGIF() { if let top = stack.top { exportGIF(top) } }
    var selftestTop: CardModel? { stack.top }
    #endif

    // MARK: - Thao tác trên thẻ

    private func actions(for card: CardModel) -> CardActions {
        if card.video != nil { return videoActions(for: card) }
        return CardActions(
            copy: { [weak self] in self?.output.copyToClipboard(card.image) },
            save: { [weak self] in self?.save(card) },
            showInFinder: {
                guard let url = card.fileURL else { return }
                NSWorkspace.shared.activateFileViewerSelecting([url.resolvingSymlinksInPath()])
            },
            delete: { [weak self] in self?.delete(card) },
            close: { [weak self] in self?.remove(card) },
            chooseFolder: { [weak self] in self?.retrySave(card) },
            edit: { [weak self] in
                guard let id = card.item?.id else { return }
                self?.collapse()
                self?.onEdit?(id)
            },
            translate: { [weak self] in
                guard let id = card.item?.id else { return }
                self?.collapse()
                self?.onTranslate?(id)
            },
            gif: {},
            showNotice: {}
        )
    }

    private func videoActions(for card: CardModel) -> CardActions {
        CardActions(
            copy: { [weak self] in
                guard let url = card.video?.url else { return }
                self?.videos.copyFile(url)
                self?.flash(card, "Đã copy file")
            },
            save: { [weak self] in self?.saveVideo(card) },
            showInFinder: {
                guard let url = card.fileURL else { return }
                NSWorkspace.shared.activateFileViewerSelecting([url])
            },
            delete: { [weak self] in
                guard let self else { return }
                remove(card)
                guard let url = card.video?.url else { return }
                Task { try? await self.output.deleteFile(url) }
            },
            close: { [weak self] in self?.remove(card) },
            chooseFolder: { [weak self] in
                guard let self, output.folders.chooseFolder() else { return }
                saveVideo(card)
            },
            edit: { [weak self] in
                self?.collapse()
                self?.onTrim?(card)
            },
            translate: {},
            gif: { [weak self] in self?.exportGIF(card) },
            showNotice: {
                guard let url = card.noticeURL else { return }
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        )
    }

    /// Dòng trạng thái tạm (vd. "Đã copy file"), tự tắt sau 1,5 giây.
    private func flash(_ card: CardModel, _ text: String) {
        card.notice = text
        card.noticeURL = nil
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if card.notice == text { card.notice = nil }
        }
    }

    /// Clip đang ở thư mục tạm: chuyển vào thư mục lưu. Đã lưu: Lưu thành… chép tới chỗ khác.
    private func saveVideo(_ card: CardModel) {
        guard var clip = card.video else { return }
        if card.fileURL == nil {
            Task {
                let result = await videos.save(clip.url)
                card.saveError = result.error?.localizedDescription
                guard let url = result.fileURL else { return }
                clip.url = url
                clip.isSaved = true
                card.video = clip
                card.fileURL = url
            }
            return
        }
        hideTask?.cancel()
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.mpeg4Movie]
        savePanel.canCreateDirectories = true
        savePanel.nameFieldStringValue = clip.url.lastPathComponent
        NSApp.activate()
        guard savePanel.runModal() == .OK, let url = savePanel.url else { return scheduleHide() }
        do {
            try? FileManager.default.removeItem(at: url)
            try FileManager.default.copyItem(at: clip.url, to: url)
        } catch {
            card.saveError = error.localizedDescription
        }
        scheduleHide()
    }

    /// GIF của cả clip vào thư mục lưu; tiến trình hiện trên thẻ.
    private func exportGIF(_ card: CardModel) {
        guard let clip = card.video, card.notice?.hasPrefix("Đang tạo GIF") != true else { return }
        hideTask?.cancel()
        guard Self.confirmLongGIF(clip.duration) else { return scheduleHide() }
        Task {
            card.notice = "Đang tạo GIF…"
            card.noticeURL = nil
            do {
                let (url, frames) = try await saveGIF(of: clip, range: nil) { p in
                    Task { @MainActor in
                        if card.notice?.hasPrefix("Đang tạo GIF") == true { card.notice = "Đang tạo GIF… \(Int(p * 100))%" }
                    }
                }
                selftest("stack: GIF \(frames) khung → \(url.path)")
                card.notice = "Đã lưu GIF"
                card.noticeURL = url
            } catch {
                card.notice = "Không tạo được GIF"
                card.noticeURL = nil
                selftest("stack: GIF lỗi \(error)")
            }
            scheduleHide()
        }
    }

    /// Ghi GIF cạnh các ảnh chụp, tên theo clip. Dùng chung cho thẻ và cửa sổ cắt.
    func saveGIF(of clip: VideoClip, range: ClosedRange<Double>?,
                 progress: @escaping @Sendable (Double) -> Void) async throws -> (URL, Int) {
        let base = clip.url.deletingPathExtension().lastPathComponent + (range == nil ? "" : " (cắt)")
        return try await output.folders.withAccess { folder in
            let dest = FileNamer.uniqueURL(in: folder, base: base, ext: "gif")
            let frames = try await VideoExporter.exportGIF(url: clip.url, range: range, to: dest, progress: progress)
            return (dest.resolvingSymlinksInPath(), frames)
        }
    }

    /// Clip dài hơn 60 giây: hỏi trước vì GIF sẽ rất nặng.
    static func confirmLongGIF(_ duration: Double) -> Bool {
        guard duration > 60 else { return true }
        let alert = NSAlert()
        alert.messageText = "GIF sẽ rất nặng. Vẫn tạo?"
        alert.informativeText = "Clip dài \(DurationFormat.string(duration)). GIF hợp với đoạn ngắn; có thể cắt bớt trước."
        alert.addButton(withTitle: "Tạo GIF")
        alert.addButton(withTitle: "Huỷ")
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func remove(_ card: CardModel) {
        stack.remove(id: card.id)
        if stack.count <= 1 { model.isExpanded = false; stopOutsideMonitor() }
        refresh(animated: true)
    }

    /// Tắt tự lưu: lưu vào thư mục lưu. Ngược lại: Lưu thành… chọn chỗ khác.
    private func save(_ card: CardModel) {
        if !prefs.autoSave, card.fileURL == nil {
            Task { await saveToFolder(card) }
            return
        }
        hideTask?.cancel()
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.png, .jpeg]
        savePanel.canCreateDirectories = true
        savePanel.nameFieldStringValue = card.fileURL?.lastPathComponent ?? "\(FileNamer.baseName(for: Date())).png"
        NSApp.activate()
        guard savePanel.runModal() == .OK, let url = savePanel.url else { return scheduleHide() }
        let format: ImageFormat = url.pathExtension.lowercased() == "png" ? .png : .jpg
        do {
            try ImageEncoder.data(from: card.image, format: format).write(to: url, options: .atomic)
        } catch {
            card.saveError = error.localizedDescription
        }
        scheduleHide()
    }

    private func saveToFolder(_ card: CardModel) async {
        let result = await output.saveFile(card.image)
        card.fileURL = result.fileURL
        card.saveError = result.error?.localizedDescription
        if let id = card.item?.id, let url = result.fileURL { try? await history?.setExportedURL(url, for: id) }
    }

    private func delete(_ card: CardModel) {
        remove(card)
        Task {
            if let url = card.fileURL { try? await output.deleteFile(url) }
            if let id = card.item?.id { try? await history?.remove(id) }
        }
    }

    private func retrySave(_ card: CardModel) {
        hideTask?.cancel()
        guard output.folders.chooseFolder() else { return scheduleHide() }
        Task {
            await saveToFolder(card)
            scheduleHide()
        }
    }
}
