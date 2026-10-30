import CoreGraphics
@testable import ChupCore
import XCTest

final class StackGridTests: XCTestCase {
    private let laptop = CGSize(width: 864, height: 540)     // 60 % của màn 1440×900

    func testFewCardsStayOneColumn() {
        let g = StackGrid(count: 3, maxSize: laptop)
        XCTAssertEqual(g.columns, 1)
        XCTAssertEqual(g.rows, 3)
    }

    func testManyCardsSpreadIntoColumns() {
        let g = StackGrid(count: 12, maxSize: laptop)
        XCTAssertGreaterThan(g.columns, 1)
        XCTAssertLessThanOrEqual(g.contentSize.height, laptop.height)
        XCTAssertLessThanOrEqual(g.contentSize.width, laptop.width)
    }

    func testCappedColumnsScrollWhenTooMany() {
        let g = StackGrid(count: 20, maxSize: laptop)
        XCTAssertEqual(g.columns, 4)
        XCTAssertEqual(g.rows, 5)
    }

    func testNarrowScreenLimitsColumns() {
        let g = StackGrid(count: 20, maxSize: CGSize(width: 380, height: 300))
        XCTAssertEqual(g.columns, 2)
    }

    func testNewestStartsAtCornerNearScreenEdge() {
        let g = StackGrid(count: 5, maxSize: CGSize(width: 864, height: 400))   // 2 cột × 3 hàng
        XCTAssertEqual(g.columns, 2)
        // Trên-trái: mới nhất ở hàng trên, cột trái.
        XCTAssertEqual(g.slot(0, position: .topLeft).row, 0)
        XCTAssertEqual(g.slot(0, position: .topLeft).column, 0)
        // Dưới-phải: mới nhất ở hàng dưới, cột phải.
        XCTAssertEqual(g.slot(0, position: .bottomRight).row, 2)
        XCTAssertEqual(g.slot(0, position: .bottomRight).column, 1)
        // Thẻ cũ nhất ở hàng xa mép nhất.
        XCTAssertEqual(g.slot(4, position: .bottomLeft).row, 0)
        XCTAssertEqual(g.slot(4, position: .topLeft).row, 2)
    }

    func testSlotsAreUnique() {
        for position in OverlayPosition.allCases {
            let g = StackGrid(count: 7, maxSize: CGSize(width: 864, height: 300))
            let slots = (0..<7).map { g.slot($0, position: position) }
            XCTAssertEqual(Set(slots.map { $0.row * 10 + $0.column }).count, 7, "\(position)")
        }
    }
}
