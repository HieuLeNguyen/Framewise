import AppKit
import SwiftUI

/// Cửa sổ Cài đặt. Dùng NSWindow riêng vì app không có menu bar (LSUIElement) và mở Settings scene
/// của SwiftUI bằng code không ổn định từ macOS 14.
@MainActor
final class SettingsWindowController: NSWindowController {
    private let model: SettingsModel

    init(model: SettingsModel) {
        self.model = model
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Cài đặt Framewise"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SettingsView(model: model))
        super.init(window: window)
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("không dùng") }

    func show() {
        model.refreshFolder()
        model.refreshRecordOptions()
        NSApp.activate()
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
    }
}
