import AppKit
import ChupCore
import SwiftUI

/// Cửa sổ chỉnh sửa một ảnh: thanh công cụ, canvas, thanh thuộc tính.
@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    let state: EditorState
    let canvas: CanvasView
    let saver: EditorSaver
    let translator: TranslateController
    private let output: OutputService
    var onClose: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    private var closeConfirmed = false

    init(state: EditorState, saver: EditorSaver, output: OutputService, prefs: Preferences) {
        self.state = state
        self.saver = saver
        self.output = output
        translator = TranslateController(state: state, prefs: prefs)
        canvas = CanvasView(state: state)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentMinSize = CGSize(width: 720, height: 420)
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self
        updateTitle()

        let actions = makeActions()
        let toolbar = NSHostingView(rootView: EditorToolbar(state: state, translator: translator, actions: actions))
        let bottom = NSHostingView(rootView: EditorBottomBar(state: state, translator: translator, actions: actions))
        let stack = NSStackView(views: [toolbar, canvas, bottom])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.distribution = .fill
        // Không để SwiftUI tự đề xuất kích thước cho cửa sổ: tránh vòng cập nhật ràng buộc làm AppKit ném ngoại lệ.
        toolbar.sizingOptions = []
        bottom.sizingOptions = []
        toolbar.heightAnchor.constraint(equalToConstant: EditorBarsLayout.toolbarHeight).isActive = true
        bottom.heightAnchor.constraint(equalToConstant: EditorBarsLayout.bottomHeight).isActive = true
        canvas.setContentHuggingPriority(.defaultLow, for: .vertical)
        window.contentView = stack
        // NSStackView không tự kéo giãn view con theo chiều ngang.
        for v in [toolbar, canvas, bottom] { v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        canvas.commandHandler = { [weak self] command in self?.perform(command) }
        canvas.isTranslating = { [weak self] in self?.translator.isBusy ?? false }
        // Cầu nối Translation cần nằm trong một cửa sổ đang hiện (hộp thoại tải gói gắn vào cửa sổ này).
        bottom.addSubview(translator.host.view)
        sizeToImage()
    }

    required init?(coder: NSCoder) { fatalError("không dùng") }

    private func updateTitle() {
        let name = state.item.exportedPath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Framewise"
        window?.title = state.readOnly ? "\(name) — chỉ xem" : name
    }

    func bringToFront() {
        NSApp.activate()
        // macOS chỉ cho app tự kích hoạt khi có thao tác người dùng; vẫn đưa cửa sổ lên trên cùng.
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(canvas)
        if let notice = state.notice, let window {
            state.notice = nil
            let a = NSAlert()
            a.messageText = notice
            a.beginSheetModal(for: window)
        }
    }

    /// Vừa ảnh (theo điểm của màn hình), tối đa 85% vùng hiển thị của màn hình có con trỏ.
    private func sizeToImage() {
        guard let window else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let scale = screen?.backingScaleFactor ?? 2
        let image = state.document.transform.outputSize
        let chrome = CGSize(width: 48, height: 48 + EditorBarsLayout.toolbarHeight + EditorBarsLayout.bottomHeight)
        let size = CGSize(width: min(max(image.width / scale + chrome.width, 720), visible.width * 0.85),
                          height: min(max(image.height / scale + chrome.height, 420), visible.height * 0.85))
        let frame = window.frameRect(forContentRect: CGRect(origin: .zero, size: size))
        window.setFrame(CGRect(x: visible.midX - frame.width / 2, y: visible.midY - frame.height / 2,
                               width: frame.width, height: frame.height), display: false)
    }

    // MARK: - Thao tác

    private func makeActions() -> EditorActions {
        EditorActions(
            selectTool: { [weak self] tool in
                guard let self else { return }
                canvas.finishTextEditing()
                if state.tool == .crop, tool != .crop { canvas.cancelCrop() }
                state.selectTool(tool)
                focusCanvas()
            },
            undo: { [weak self] in self?.perform(.undo) },
            redo: { [weak self] in self?.perform(.redo) },
            copy: { [weak self] in self?.perform(.copy) },
            save: { [weak self] in self?.perform(.save) },
            chooseFolder: { [weak self] in
                guard let self, output.folders.chooseFolder() else { return }
                Task { _ = await self.saver.save(forceNewFile: true); self.updateTitle() }
            },
            rotate: { [weak self] cw in self?.state.rotate(clockwise: cw) },
            flip: { [weak self] h in self?.state.flip(horizontal: h) },
            aspectChanged: { [weak self] in self?.canvas.applyAspectToDraft(); self?.focusCanvas() },
            applyCrop: { [weak self] in self?.canvas.applyCrop(); self?.focusCanvas() },
            cancelCrop: { [weak self] in self?.canvas.cancelCrop(); self?.focusCanvas() },
            focusCanvas: { [weak self] in self?.focusCanvas() },
            openSettings: { [weak self] in self?.onOpenSettings?() },
            dragView: { [weak self] in
                let v = DragSourceView(frame: CGRect(x: 0, y: 0, width: 64, height: 28))
                v.makeFile = { self?.saver.temporaryFile() }
                v.makeThumbnail = {
                    guard let image = self?.saver.render() else { return nil }
                    return NSImage(cgImage: image, size: CGSize(width: image.width, height: image.height))
                }
                return v
            },
            translate: { [weak self] in self?.perform(.translate) },
            copyText: { [weak self] in self?.perform(.copyText) }
        )
    }

    private func focusCanvas() { window?.makeFirstResponder(canvas) }

    func perform(_ command: EditorCommand) {
        canvas.finishTextEditing()
        switch command {
        case .undo: state.performUndo()
        case .redo: state.performRedo()
        case .copy: saver.copy()
        case .save: Task { _ = await saver.save(); updateTitle() }
        case .translate: translate(replace: true)
        case .toggleTranslation:
            if translator.hasTranslation { translator.setShowTranslation(!state.document.showTranslation) }
            else { translate(replace: false) }
        case .copyText: translator.copyText()
        case .cancelTranslation: translator.cancel()
        }
        focusCanvas()
    }

    /// Dịch; đã có bản dịch thì hỏi trước khi thay.
    func translate(replace: Bool) {
        guard !translator.isBusy, !state.readOnly else { return }
        guard translator.hasTranslation, let window else { return translator.start() }
        let a = NSAlert()
        a.messageText = "Thay bản dịch hiện có?"
        a.informativeText = "Các chỗ bạn đã sửa trong bản dịch sẽ mất (hoàn tác được)."
        a.addButton(withTitle: "Dịch lại")
        a.addButton(withTitle: "Huỷ")
        a.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated { if response == .alertFirstButtonReturn { self?.translator.start() } }
        }
    }

    // MARK: - Đóng

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        canvas.finishTextEditing()
        guard state.isDirty, !state.readOnly, !closeConfirmed else { return true }
        let alert = Self.unsavedAlert()
        alert.beginSheetModal(for: sender) { [weak self] response in
            MainActor.assumeIsolated {
                guard let self else { return }
                switch response {
                case .alertFirstButtonReturn:
                    Task {
                        if await self.saver.save() { self.forceClose() }
                    }
                case .alertSecondButtonReturn:
                    self.forceClose()
                default:
                    break
                }
            }
        }
        return false
    }

    /// Hỏi lưu bằng hộp thoại modal (khi thoát app). Trả `false` nếu người dùng huỷ.
    func confirmBeforeQuit() async -> Bool {
        canvas.finishTextEditing()
        guard state.isDirty, !state.readOnly else { return true }
        bringToFront()
        switch Self.unsavedAlert().runModal() {
        case .alertFirstButtonReturn: return await saver.save()
        case .alertSecondButtonReturn: return true
        default: return false
        }
    }

    private static func unsavedAlert() -> NSAlert {
        let a = NSAlert()
        a.messageText = "Lưu thay đổi trước khi đóng?"
        a.informativeText = "Nét vẽ chưa lưu sẽ mất."
        a.addButton(withTitle: "Lưu")
        a.addButton(withTitle: "Không lưu")
        a.addButton(withTitle: "Huỷ")
        return a
    }

    private func forceClose() {
        closeConfirmed = true
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        translator.cancel()
        onClose?()
    }
}

/// Lệnh bàn phím chuyển từ canvas lên cửa sổ.
enum EditorCommand { case undo, redo, copy, save, translate, toggleTranslation, copyText, cancelTranslation }
