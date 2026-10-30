import AppKit

/// Ô nổi hiện chữ gốc của khối đang rê chuột, theo giao diện Sáng/Tối của máy.
final class LensTipPanel: NSPanel {
    private let label = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false

        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 6
        effect.layer?.masksToBounds = true
        label.font = .systemFont(ofSize: 12)
        label.textColor = .labelColor
        label.isSelectable = false
        effect.addSubview(label)
        contentView = effect
    }

    override var canBecomeKey: Bool { false }

    /// Hiện `text` dưới `block` (khung Cocoa toàn cục), thiếu chỗ thì phía trên; rộng bằng khối trong khoảng 160…480.
    func show(_ text: String, below block: CGRect) {
        let width = min(480, max(160, block.width))
        label.stringValue = text
        label.preferredMaxLayoutWidth = width - 16
        let textSize = label.fittingSize
        let size = CGSize(width: width, height: ceil(textSize.height) + 12)
        label.frame = CGRect(x: 8, y: 6, width: width - 16, height: ceil(textSize.height))
        let visible = NSScreen.screens.first { $0.frame.intersects(block) }?.visibleFrame ?? block
        var origin = CGPoint(x: block.minX, y: block.minY - 4 - size.height)
        if origin.y < visible.minY { origin.y = block.maxY + 4 }
        origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
        setFrame(CGRect(origin: origin, size: size), display: true)
        orderFrontRegardless()
    }
}
