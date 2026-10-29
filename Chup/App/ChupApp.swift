import SwiftUI

@main
struct ChupApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Cửa sổ Cài đặt là SettingsWindowController (NSWindow riêng); scene này chỉ để App có body.
        Settings { EmptyView() }
    }
}
