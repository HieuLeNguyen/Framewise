import XCTest
@testable import ChupCore

final class FileNamerTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return c
    }()

    func testBaseNameFormat() {
        let date = calendar.date(from: DateComponents(year: 2026, month: 10, day: 28, hour: 23, minute: 41, second: 5))!
        XCTAssertEqual(FileNamer.baseName(for: date, calendar: calendar), "Chụp 2026-10-28 lúc 23.41.05")
    }

    func testUniqueURLWithoutConflict() {
        let dir = URL(fileURLWithPath: "/tmp/x")
        let url = FileNamer.uniqueURL(in: dir, base: "A", ext: "png", exists: { _ in false })
        XCTAssertEqual(url.lastPathComponent, "A.png")
    }

    func testUniqueURLAddsSuffixOnConflict() {
        let dir = URL(fileURLWithPath: "/tmp/x")
        let taken: Set<String> = ["A.png", "A (2).png"]
        let url = FileNamer.uniqueURL(in: dir, base: "A", ext: "png", exists: { taken.contains($0.lastPathComponent) })
        XCTAssertEqual(url.lastPathComponent, "A (3).png")
    }
}
