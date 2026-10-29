import AppKit

/// Panel nổi không kích hoạt app, chứa chồng thẻ. Được làm key khi xoè để nhận Esc.
final class QuickOverlayPanel: NSPanel {
    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 200, height: 150),
                   styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
    }

    override var canBecomeKey: Bool { true }
}
