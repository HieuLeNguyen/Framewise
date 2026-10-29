import AppKit

/// Biểu tượng và menu trên thanh menu. Các mục chụp sẽ được thêm ở Nhiệm vụ 12.
@MainActor
final class MenuBarController {
    private let statusItem: NSStatusItem

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Chụp")

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Thoát Chụp", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }
}
