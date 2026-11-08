import AppKit
import ChupCore

/// Biểu tượng và menu trên thanh menu.
@MainActor
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let onCapture: (CaptureCoordinator.Mode) -> Void
    var onShowRecent: (() -> Void)?
    var onSettings: (() -> Void)?
    var onLens: (() -> Void)?
    var onScroll: (() -> Void)?
    var onToolbar: (() -> Void)?
    var onStopRecording: (() -> Void)?
    var onShortcutGuide: (() -> Void)?
    private var menu: NSMenu?
    private var recordingTimer: Timer?

    init(hotkeysFailed: Bool, onCapture: @escaping (CaptureCoordinator.Mode) -> Void) {
        self.onCapture = onCapture
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Framewise")

        let menu = NSMenu()
        if hotkeysFailed {
            menu.addItem(item("⚠️ Phím tắt chưa hoạt động", #selector(showHotkeyHelp)))
            menu.addItem(.separator())
        }
        // Phím tắt chỉ hiện làm nhãn; đã đăng ký toàn cục bằng HotkeyService.
        menu.addItem(item("Chụp vùng", #selector(captureRegion), shortcut: "4"))
        menu.addItem(item("Chụp cửa sổ", #selector(captureWindow)))
        menu.addItem(item("Chụp toàn màn hình", #selector(captureFullScreen), shortcut: "3"))
        menu.addItem(item("Chụp trang dài", #selector(scroll)))
        menu.addItem(item("Dịch trên màn hình", #selector(lens), shortcut: "2"))
        menu.addItem(item("Thanh công cụ chụp…", #selector(toolbar), shortcut: "5"))
        menu.addItem(.separator())
        menu.addItem(item("Hiện ảnh vừa chụp", #selector(showRecent)))
        menu.addItem(item("Phím tắt không ăn?…", #selector(showShortcutGuide)))
        let settings = NSMenuItem(title: "Cài đặt…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Thoát Framewise", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        self.menu = menu
    }

    /// Đang quay: ô vuông đỏ kèm đồng hồ, bấm là dừng (không mở menu). `nil`: trở lại như cũ.
    func setRecording(_ start: Date?) {
        recordingTimer?.invalidate()
        recordingTimer = nil
        guard let button = statusItem.button else { return }
        guard let start else {
            statusItem.length = NSStatusItem.squareLength
            button.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Framewise")
            button.title = ""
            button.imagePosition = .imageOnly
            button.action = nil
            statusItem.menu = menu
            return
        }
        statusItem.menu = nil
        statusItem.length = NSStatusItem.variableLength
        let config = NSImage.SymbolConfiguration(paletteColors: [.systemRed])
        button.image = NSImage(systemSymbolName: "stop.fill", accessibilityDescription: "Dừng quay")?
            .withSymbolConfiguration(config)
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        button.target = self
        button.action = #selector(stopRecording)
        button.toolTip = "Dừng quay (⇧⌘5)"
        button.title = " " + DurationFormat.string(0)
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.statusItem.button?.title = " " + DurationFormat.string(Date().timeIntervalSince(start))
            }
        }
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
    @objc private func scroll() { onScroll?() }
    @objc private func toolbar() { onToolbar?() }
    @objc private func stopRecording() { onStopRecording?() }
    @objc private func showRecent() { onShowRecent?() }
    @objc private func openSettings() { onSettings?() }

    @objc private func showShortcutGuide() { onShortcutGuide?() }

    @objc private func showHotkeyHelp() {
        let alert = NSAlert()
        alert.messageText = "Phím tắt ⌘⇧2/3/4/5 đang bị app khác giữ"
        alert.informativeText = "Thoát các app chụp màn hình khác đang giữ phím này, rồi mở lại Framewise. Phím chụp có sẵn của macOS thì tắt theo hướng dẫn."
        alert.addButton(withTitle: "Xem hướng dẫn")
        alert.addButton(withTitle: "Đóng")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { onShortcutGuide?() }
    }
}
