import AppKit

/// Cửa sổ phủ kín một màn hình trong lúc chọn vùng. Trong suốt để video bên dưới vẫn chạy.
final class SelectionOverlayWindow: NSWindow {
    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        setFrame(frame, display: false)
    }

    // Cửa sổ không viền mặc định không nhận bàn phím; cần để bắt Esc và Space.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
