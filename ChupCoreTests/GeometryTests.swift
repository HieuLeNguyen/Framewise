import XCTest
@testable import ChupCore

final class GeometryTests: XCTestCase {
    func testRectFromDragIsNormalizedWhenDraggingBackwards() {
        let r = Geometry.rect(from: CGPoint(x: 100, y: 80), to: CGPoint(x: 40, y: 20))
        XCTAssertEqual(r, CGRect(x: 40, y: 20, width: 60, height: 60))
    }

    func testPixelRectFlipsYAndScalesOnRetina() {
        // Màn hình 1000x800 điểm, chọn vùng ở góc dưới-trái (Cocoa) → góc dưới-trái của ảnh (gốc trên-trái)
        let px = Geometry.pixelRect(forSelection: CGRect(x: 10, y: 20, width: 100, height: 50),
                                    screenSizeInPoints: CGSize(width: 1000, height: 800), scale: 2)
        XCTAssertEqual(px, CGRect(x: 20, y: 1460, width: 200, height: 100))
    }

    func testPixelRectAtScale1() {
        let px = Geometry.pixelRect(forSelection: CGRect(x: 0, y: 700, width: 50, height: 100),
                                    screenSizeInPoints: CGSize(width: 1000, height: 800), scale: 1)
        XCTAssertEqual(px, CGRect(x: 0, y: 0, width: 50, height: 100))
    }

    func testPixelRectIsClippedToScreen() {
        let px = Geometry.pixelRect(forSelection: CGRect(x: -20, y: 780, width: 60, height: 60),
                                    screenSizeInPoints: CGSize(width: 1000, height: 800), scale: 1)
        XCTAssertEqual(px, CGRect(x: 0, y: 0, width: 40, height: 20))
    }

    func testPixelRectOutsideScreenIsNull() {
        let px = Geometry.pixelRect(forSelection: CGRect(x: 2000, y: 0, width: 10, height: 10),
                                    screenSizeInPoints: CGSize(width: 1000, height: 800), scale: 2)
        XCTAssertTrue(px.isNull)
    }

    func testCGToCocoaOnPrimaryScreen() {
        let r = Geometry.cocoaRect(fromCG: CGRect(x: 100, y: 50, width: 300, height: 200), primaryScreenHeight: 900)
        XCTAssertEqual(r, CGRect(x: 100, y: 650, width: 300, height: 200))
    }

    func testCGToCocoaOnSecondaryScreenAbovePrimary() {
        // Màn hình phụ đặt phía trên màn hình chính: y của CG là số âm
        let r = Geometry.cocoaRect(fromCG: CGRect(x: 0, y: -1000, width: 400, height: 300), primaryScreenHeight: 900)
        XCTAssertEqual(r, CGRect(x: 0, y: 1600, width: 400, height: 300))
    }

    func testTinySelectionCountsAsClick() {
        XCTAssertTrue(Geometry.isClick(CGRect(x: 0, y: 0, width: 3, height: 100)))
        XCTAssertTrue(Geometry.isClick(CGRect(x: 0, y: 0, width: 100, height: 3.9)))
        XCTAssertFalse(Geometry.isClick(CGRect(x: 0, y: 0, width: 4, height: 4)))
    }
}
