import AppKit

/// Cửa sổ phủ kín một màn hình trong lúc chọn vùng.
final class SelectionOverlayWindow: NSWindow {
    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = true
        hasShadow = false
        backgroundColor = .black
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        setFrame(frame, display: false)
    }

    // Cửa sổ không viền mặc định không nhận bàn phím; cần để bắt Esc và Space.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
