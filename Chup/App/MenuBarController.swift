import AppKit

/// Biểu tượng và menu trên thanh menu.
@MainActor
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let onCapture: (CaptureCoordinator.Mode) -> Void
    var onShowRecent: (() -> Void)?
    var onSettings: (() -> Void)?
    var onLens: (() -> Void)?
    var onToolbar: (() -> Void)?

    init(hotkeysFailed: Bool, onCapture: @escaping (CaptureCoordinator.Mode) -> Void) {
        self.onCapture = onCapture
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Chụp")

        let menu = NSMenu()
        if hotkeysFailed {
            menu.addItem(item("⚠️ Phím tắt chưa hoạt động", #selector(showHotkeyHelp)))
            menu.addItem(.separator())
        }
        // Phím tắt chỉ hiện làm nhãn; đã đăng ký toàn cục bằng HotkeyService.
        menu.addItem(item("Chụp vùng", #selector(captureRegion), shortcut: "4"))
        menu.addItem(item("Chụp cửa sổ", #selector(captureWindow)))
        menu.addItem(item("Chụp toàn màn hình", #selector(captureFullScreen), shortcut: "3"))
        menu.addItem(item("Dịch trên màn hình", #selector(lens), shortcut: "2"))
        menu.addItem(item("Thanh công cụ chụp…", #selector(toolbar), shortcut: "5"))
        menu.addItem(.separator())
        menu.addItem(item("Hiện ảnh vừa chụp", #selector(showRecent)))
        let settings = NSMenuItem(title: "Cài đặt…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Thoát Chụp", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    private func item(_ title: String, _ action: Selector, shortcut: String? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        if let shortcut {
            // Chỉ để hiển thị "⇧⌘4" bên phải; menu đóng nên không xung đột với phím toàn cục.
            item.keyEquivalent = shortcut
            item.keyEquivalentModifierMask = [.command, .shift]
            item.allowsKeyEquivalentWhenHidden = false
        }
        return item
    }

    @objc private func captureRegion() { onCapture(.region) }
    @objc private func captureWindow() { onCapture(.window) }
    @objc private func captureFullScreen() { onCapture(.fullScreen) }
    @objc private func lens() { onLens?() }
    @objc private func toolbar() { onToolbar?() }
    @objc private func showRecent() { onShowRecent?() }
    @objc private func openSettings() { onSettings?() }

    @objc private func showHotkeyHelp() {
        let alert = NSAlert()
        alert.messageText = "Phím tắt ⌘⇧2/3/4/5 đang bị app khác giữ"
        alert.informativeText = "Tắt phím chụp màn hình của macOS (Cài đặt → Bàn phím → Phím tắt → Ảnh màn hình) và của các app chụp khác, rồi mở lại Chụp."
        NSApp.activate()
        alert.runModal()
    }
}
