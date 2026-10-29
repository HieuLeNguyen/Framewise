import XCTest
@testable import ChupCore

final class OverlayPositionTests: XCTestCase {
    private let size = CGSize(width: 200, height: 150)
    // Dock bên trái (minX > 0) và Dock bên dưới (minY > 0)
    private let dockLeft = CGRect(x: 80, y: 0, width: 1360, height: 875)
    private let dockBottom = CGRect(x: 0, y: 70, width: 1440, height: 805)

    func testFramesStayInsideVisible() {
        for visible in [dockLeft, dockBottom] {
            for p in OverlayPosition.allCases {
                let f = p.frame(for: size, in: visible)
                XCTAssertTrue(visible.contains(f), "\(p) \(f) trong \(visible)")
                XCTAssertEqual(f.size, size)
            }
        }
    }

    func testCorners() {
        XCTAssertEqual(OverlayPosition.bottomLeft.frame(for: size, in: dockLeft).origin, CGPoint(x: 96, y: 16))
        XCTAssertEqual(OverlayPosition.topRight.frame(for: size, in: dockBottom).origin, CGPoint(x: 1440 - 16 - 200, y: 875 - 16 - 150))
        XCTAssertEqual(OverlayPosition.bottomCenter.frame(for: size, in: dockBottom).midX, 720)
        XCTAssertEqual(OverlayPosition.topCenter.frame(for: size, in: dockBottom).maxY, 875 - 16)
    }

    func testNearest() {
        let v = dockBottom
        XCTAssertEqual(OverlayPosition.nearest(to: CGPoint(x: 50, y: 100), size: size, in: v), .bottomLeft)
        XCTAssertEqual(OverlayPosition.nearest(to: CGPoint(x: 1400, y: 850), size: size, in: v), .topRight)
        XCTAssertEqual(OverlayPosition.nearest(to: CGPoint(x: 720, y: 120), size: size, in: v), .bottomCenter)
        XCTAssertEqual(OverlayPosition.nearest(to: CGPoint(x: 700, y: 860), size: size, in: v), .topCenter)
    }

    func testExpandDirectionAndSides() {
        XCTAssertTrue(OverlayPosition.bottomRight.expandsUpward)
        XCTAssertFalse(OverlayPosition.topCenter.expandsUpward)
        XCTAssertTrue(OverlayPosition.topRight.isTrailing)
        XCTAssertFalse(OverlayPosition.bottomCenter.isTrailing)
    }
}

final class OverlayStackTests: XCTestCase {
    struct Item: Identifiable, Equatable { let id: Int }

    func testPushLimitDropsOldest() {
        var s = OverlayStack<Item>(limit: 20)
        for i in 1...21 { s.push(Item(id: i)) }
        XCTAssertEqual(s.count, 20)
        XCTAssertEqual(s.items.first?.id, 2)
        XCTAssertEqual(s.top?.id, 21)
    }

    func testRemoveKeepsOrder() {
        var s = OverlayStack<Item>()
        [1, 2, 3, 4].forEach { s.push(Item(id: $0)) }
        s.remove(id: 2)
        XCTAssertEqual(s.items.map(\.id), [1, 3, 4])
        s.removeAll()
        XCTAssertTrue(s.isEmpty)
    }
}

final class AfterCapturePreferencesTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUp() {
        suite = "ChupAfter.\(UUID())"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func testDefaults() {
        let p = Preferences(defaults: defaults)
        XCTAssertEqual(p.afterCapture, .stack)
        XCTAssertEqual(p.overlayPosition, .bottomLeft)
        XCTAssertEqual(p.overlayAutoHide, 6)
    }

    func testRoundTrip() {
        let p = Preferences(defaults: defaults)
        p.afterCapture = .nothing
        p.overlayPosition = .topRight
        p.overlayAutoHide = 0
        let q = Preferences(defaults: defaults)
        XCTAssertEqual(q.afterCapture, .nothing)
        XCTAssertEqual(q.overlayPosition, .topRight)
        XCTAssertEqual(q.overlayAutoHide, 0)
    }

    func testMigratesOldOpenEditorFlag() {
        defaults.set(true, forKey: "openEditorAfterCapture")
        XCTAssertEqual(Preferences(defaults: defaults).afterCapture, .editor)
    }
}
