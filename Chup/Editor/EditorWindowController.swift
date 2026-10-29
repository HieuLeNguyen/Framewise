import AppKit
import ChupCore

/// Cửa sổ chỉnh sửa một ảnh.
@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    let state: EditorState
    let canvas: CanvasView
    var onClose: (() -> Void)?

    init(state: EditorState) {
        self.state = state
        canvas = CanvasView(state: state)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentMinSize = CGSize(width: 640, height: 420)
        window.title = state.item.exportedPath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Chụp"
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self
        window.contentView = canvas
        sizeToImage()
    }

    required init?(coder: NSCoder) { fatalError("không dùng") }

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
        let chrome = CGSize(width: 48, height: 48 + CanvasView.chromeHeight)
        let size = CGSize(width: min(max(image.width / scale + chrome.width, 640), visible.width * 0.85),
                          height: min(max(image.height / scale + chrome.height, 420), visible.height * 0.85))
        let frame = window.frameRect(forContentRect: CGRect(origin: .zero, size: size))
        window.setFrame(CGRect(x: visible.midX - frame.width / 2, y: visible.midY - frame.height / 2,
                               width: frame.width, height: frame.height), display: false)
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}
