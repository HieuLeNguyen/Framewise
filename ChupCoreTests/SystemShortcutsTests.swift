import XCTest
@testable import ChupCore

/// Hướng dẫn tắt phím chụp của macOS phải khớp với đúng các phím Framewise đăng ký.
final class SystemShortcutsTests: XCTestCase {
    func testCoversEveryConflictingFramewiseKey() {
        let combos = Set(SystemShortcuts.screenshot.compactMap(\.combo))
        XCTAssertEqual(combos, [.fullScreen, .region, .toolbar])
        // ⇧⌘2 (dịch trên màn hình) không phải phím của macOS nên không nằm trong danh sách
        XCTAssertFalse(combos.contains(.lens))
    }

    func testListsAllFiveMacOSScreenshotKeys() {
        XCTAssertEqual(SystemShortcuts.screenshot.map(\.keys), ["⇧⌘3", "⌃⇧⌘3", "⇧⌘4", "⌃⇧⌘4", "⇧⌘5"])
        XCTAssertEqual(Set(SystemShortcuts.screenshot.map(\.systemTitle)).count, 5)
    }

    func testOpensSystemSettingsOnly() {
        XCTAssertEqual(SystemShortcuts.keyboardSettingsURL.scheme, "x-apple.systempreferences")
        XCTAssertFalse(SystemShortcuts.steps.isEmpty)
    }

    func testGuideShownFlagRoundTrips() {
        let name = "ChupTests.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let p = Preferences(defaults: defaults)
        XCTAssertFalse(p.shortcutGuideShown)
        p.shortcutGuideShown = true
        XCTAssertTrue(Preferences(defaults: defaults).shortcutGuideShown)
    }
}
