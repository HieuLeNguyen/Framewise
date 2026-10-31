import XCTest
@testable import ChupCore

final class RecordFileNameTests: XCTestCase {
    func testVideoPrefix() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        let date = cal.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: 9, minute: 5, second: 7))!
        XCTAssertEqual(FileNamer.baseName(for: date, prefix: "Quay", calendar: cal), "Quay 2026-10-30 lúc 09.05.07")
        XCTAssertEqual(FileNamer.baseName(for: date, calendar: cal), "Chụp 2026-10-30 lúc 09.05.07")
    }
}

final class DurationFormatTests: XCTestCase {
    func testFormats() {
        XCTAssertEqual(DurationFormat.string(0), "0:00")
        XCTAssertEqual(DurationFormat.string(7.4), "0:07")
        XCTAssertEqual(DurationFormat.string(65), "1:05")
        XCTAssertEqual(DurationFormat.string(3723), "1:02:03")
        XCTAssertEqual(DurationFormat.string(-3), "0:00")
    }
}

final class GIFPlanTests: XCTestCase {
    func testTwoSecondsAt12fps() {
        let plan = GIFPlan(duration: 2, range: nil, source: CGSize(width: 640, height: 360))
        XCTAssertEqual(plan.times.count, 24)
        XCTAssertEqual(plan.times.first!, 0, accuracy: 1e-9)
        XCTAssertEqual(plan.times[1] - plan.times[0], 1.0 / 12, accuracy: 1e-9)
        XCTAssertEqual(plan.delay, 1.0 / 12, accuracy: 1e-9)
        XCTAssertLessThan(plan.times.last!, 2)
    }

    func testRangeOnly() {
        let plan = GIFPlan(duration: 10, range: 0.5...2.5, source: CGSize(width: 640, height: 360))
        XCTAssertEqual(plan.times.count, 24)
        XCTAssertEqual(plan.times.first!, 0.5, accuracy: 1e-9)
        XCTAssertTrue(plan.times.allSatisfy { (0.5...2.5).contains($0) })
    }

    func testRangeClampedToDuration() {
        let plan = GIFPlan(duration: 1, range: 0.5...3, source: CGSize(width: 100, height: 100))
        XCTAssertEqual(plan.times.count, 6)
    }

    func testVeryShortClipHasOneFrame() {
        XCTAssertEqual(GIFPlan(duration: 0.01, range: nil, source: CGSize(width: 100, height: 100)).times, [0])
    }

    func testScaleDownToMaxWidth() {
        XCTAssertEqual(GIFPlan(duration: 1, range: nil, source: CGSize(width: 2880, height: 1800)).size,
                       CGSize(width: 800, height: 500))
    }

    func testSmallSourceKeptButEven() {
        XCTAssertEqual(GIFPlan(duration: 1, range: nil, source: CGSize(width: 640, height: 360)).size,
                       CGSize(width: 640, height: 360))
        XCTAssertEqual(GIFPlan(duration: 1, range: nil, source: CGSize(width: 333, height: 201)).size,
                       CGSize(width: 332, height: 200))
        let tall = GIFPlan(duration: 1, range: nil, source: CGSize(width: 2000, height: 1001)).size
        XCTAssertEqual(tall.width, 800)
        XCTAssertEqual(Int(tall.height) % 2, 0)
    }
}

final class RecordGeometryTests: XCTestCase {
    func testOutputSizeEven() {
        let a = RecordGeometry.outputSize(points: CGSize(width: 640, height: 360), scale: 2)
        XCTAssertEqual(a.width, 1280)
        XCTAssertEqual(a.height, 720)
        let b = RecordGeometry.outputSize(points: CGSize(width: 100.75, height: 50.6), scale: 1)
        XCTAssertEqual(b.width, 100)
        XCTAssertEqual(b.height, 50)
        let c = RecordGeometry.outputSize(points: CGSize(width: 0.4, height: 333), scale: 1)
        XCTAssertEqual(c.width, 2)
        XCTAssertEqual(c.height, 332)
    }
}

final class RecordPreferencesTests: XCTestCase {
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
        XCTAssertFalse(p.recordAudio)
        XCTAssertTrue(p.recordShowClicks)
        XCTAssertTrue(p.recordCountdown)
        XCTAssertEqual(p.recordFPS, 30)
        XCTAssertEqual(p.lastToolbarMode, .region)
    }

    func testRoundTrip() {
        let p = Preferences(defaults: defaults)
        p.recordAudio = true
        p.recordShowClicks = false
        p.recordCountdown = false
        p.recordFPS = 60
        p.lastToolbarMode = .recordScreen
        let q = Preferences(defaults: defaults)
        XCTAssertTrue(q.recordAudio)
        XCTAssertFalse(q.recordShowClicks)
        XCTAssertFalse(q.recordCountdown)
        XCTAssertEqual(q.recordFPS, 60)
        XCTAssertEqual(q.lastToolbarMode, .recordScreen)
    }

    func testFPSOnly30Or60() {
        let p = Preferences(defaults: defaults)
        p.recordFPS = 24
        XCTAssertEqual(p.recordFPS, 30)
        defaults.set(120, forKey: "recordFPS")
        XCTAssertEqual(p.recordFPS, 30)
    }
}
