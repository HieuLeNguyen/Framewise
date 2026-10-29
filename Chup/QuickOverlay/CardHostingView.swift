import AppKit
import SwiftUI

/// NSHostingView cho thẻ: `onHover` của SwiftUI không chạy trong panel không lấy focus,
/// nên tự bắt rê chuột bằng tracking area `.activeAlways`, và nhận cú bấm đầu tiên.
final class CardHostingView: NSHostingView<ThumbnailCardView> {
    var onHoverChange: ((Bool) -> Void)?
    private var area: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let new = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                 owner: self, userInfo: nil)
        addTrackingArea(new)
        area = new
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChange?(false)
    }
}
