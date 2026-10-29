import SwiftUI

@main
struct ChupApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Cửa sổ Cài đặt sẽ được thêm ở Nhiệm vụ 16
        Settings { EmptyView() }
    }
}
