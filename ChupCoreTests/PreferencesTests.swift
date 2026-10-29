import XCTest
@testable import ChupCore

final class PreferencesTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        suiteName = "ChupTests.\(UUID())"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testDefaults() {
        let p = Preferences(defaults: defaults)
        XCTAssertEqual(p.format, .png)
        XCTAssertTrue(p.autoSave)
        XCTAssertTrue(p.copyToClipboard)
        XCTAssertTrue(p.windowShadow)
        XCTAssertTrue(p.playSound)
        XCTAssertEqual(p.retention, .days30)
        XCTAssertNil(p.saveFolderBookmark)
        XCTAssertFalse(p.hasCompletedOnboarding)
        XCTAssertFalse(p.freezeScreen)
    }

    func testRoundTrip() {
        let p = Preferences(defaults: defaults)
        p.format = .jpg
        p.autoSave = false
        p.copyToClipboard = false
        p.windowShadow = false
        p.playSound = false
        p.retention = .forever
        p.saveFolderBookmark = Data([1, 2, 3])
        p.hasCompletedOnboarding = true
        p.freezeScreen = true

        let q = Preferences(defaults: defaults)
        XCTAssertEqual(q.format, .jpg)
        XCTAssertFalse(q.autoSave)
        XCTAssertFalse(q.copyToClipboard)
        XCTAssertFalse(q.windowShadow)
        XCTAssertFalse(q.playSound)
        XCTAssertEqual(q.retention, .forever)
        XCTAssertEqual(q.saveFolderBookmark, Data([1, 2, 3]))
        XCTAssertTrue(q.hasCompletedOnboarding)
        XCTAssertTrue(q.freezeScreen)
    }

    func testUnknownFormatFallsBackToPNG() {
        defaults.set("webp", forKey: "format")
        XCTAssertEqual(Preferences(defaults: defaults).format, .png)
    }

    func testRetentionIntervals() {
        XCTAssertEqual(RetentionPolicy.days7.interval, 7 * 86_400)
        XCTAssertNil(RetentionPolicy.forever.interval)
    }
}

final class EditorPreferencesTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        suiteName = "ChupEditorTests.\(UUID())"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testDefaults() {
        let p = Preferences(defaults: defaults)
        XCTAssertFalse(p.openEditorAfterCapture)
        XCTAssertTrue(p.annotationShadow)
        XCTAssertEqual(p.style(for: .highlight), EditorTool.highlight.defaultStyle)
    }

    func testRoundTrip() {
        let p = Preferences(defaults: defaults)
        p.openEditorAfterCapture = true
        p.annotationShadow = false
        var s = EditorTool.arrow.defaultStyle
        s.color = .green
        s.width = 12
        p.setStyle(s, for: .arrow)

        let q = Preferences(defaults: defaults)
        XCTAssertTrue(q.openEditorAfterCapture)
        XCTAssertFalse(q.annotationShadow)
        XCTAssertEqual(q.style(for: .arrow), s)
        XCTAssertEqual(q.style(for: .rect), EditorTool.rect.defaultStyle)
    }

    func testGarbageStyleFallsBackToDefault() {
        defaults.set(Data("rác".utf8), forKey: "style.arrow")
        XCTAssertEqual(Preferences(defaults: defaults).style(for: .arrow), EditorTool.arrow.defaultStyle)
    }
}
