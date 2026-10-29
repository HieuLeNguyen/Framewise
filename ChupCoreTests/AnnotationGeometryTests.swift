import XCTest
@testable import ChupCore

final class AnnotationGeometryTests: XCTestCase {
    private func a(_ kind: Annotation.Kind, width: Double = 6, filled: Bool = false) -> Annotation {
        var s = AnnotationStyle()
        s.width = width
        s.filled = filled
        return Annotation(kind: kind, style: s)
    }

    private func hit(_ p: CGPoint, _ x: Annotation) -> Bool {
        AnnotationGeometry.hitTest(p, in: [x]) == x.id
    }

    func testDistanceToSegmentClampsToEnds() {
        let d = AnnotationGeometry.distance(from: CGPoint(x: -3, y: 4), toSegment: .zero, CGPoint(x: 10, y: 0))
        XCTAssertEqual(d, 5, accuracy: 1e-9)
        XCTAssertEqual(AnnotationGeometry.distance(from: CGPoint(x: 5, y: 2), toSegment: .zero, CGPoint(x: 10, y: 0)), 2, accuracy: 1e-9)
    }

    func testArrowAndLine() {
        let arrow = a(.arrow(from: .zero, to: CGPoint(x: 100, y: 0)))
        XCTAssertTrue(hit(CGPoint(x: 50, y: 5), arrow))
        XCTAssertFalse(hit(CGPoint(x: 50, y: 12), arrow))
        let line = a(.line(from: .zero, to: CGPoint(x: 0, y: 100)))
        XCTAssertTrue(hit(CGPoint(x: 4, y: 50), line))
        XCTAssertFalse(hit(CGPoint(x: 20, y: 50), line))
    }

    func testHollowRectHitsBorderOnly() {
        let r = a(.rect(CGRect(x: 0, y: 0, width: 100, height: 60)))
        XCTAssertTrue(hit(CGPoint(x: 2, y: 30), r))
        XCTAssertTrue(hit(CGPoint(x: 50, y: 63), r))
        XCTAssertFalse(hit(CGPoint(x: 50, y: 30), r))
        XCTAssertFalse(hit(CGPoint(x: 120, y: 30), r))
    }

    func testFilledRectHitsInside() {
        XCTAssertTrue(hit(CGPoint(x: 50, y: 30), a(.rect(CGRect(x: 0, y: 0, width: 100, height: 60)), filled: true)))
    }

    func testEllipse() {
        let e = a(.ellipse(CGRect(x: 0, y: 0, width: 100, height: 100)))
        XCTAssertTrue(hit(CGPoint(x: 50, y: 2), e))
        XCTAssertFalse(hit(CGPoint(x: 50, y: 50), e))
        XCTAssertFalse(hit(CGPoint(x: 3, y: 3), e))
        XCTAssertTrue(hit(CGPoint(x: 50, y: 50), a(.ellipse(CGRect(x: 0, y: 0, width: 100, height: 100)), filled: true)))
    }

    func testPenAndHighlight() {
        let pen = a(.pen([.zero, CGPoint(x: 50, y: 0), CGPoint(x: 50, y: 50)]))
        XCTAssertTrue(hit(CGPoint(x: 53, y: 25), pen))
        XCTAssertFalse(hit(CGPoint(x: 25, y: 25), pen))
        let hl = a(.highlight([.zero, CGPoint(x: 100, y: 0)]), width: 20)
        XCTAssertTrue(hit(CGPoint(x: 50, y: 9), hl))
    }

    func testTextCounterRedact() {
        let text = a(.text(origin: CGPoint(x: 10, y: 10), string: "Xin chào"))
        let size = TextLayout.size(of: "Xin chào", fontSize: AnnotationStyle().fontSize)
        XCTAssertGreaterThan(size.width, 40)
        XCTAssertTrue(hit(CGPoint(x: 12, y: 12), text))
        XCTAssertFalse(hit(CGPoint(x: 10 + size.width + 20, y: 12), text))

        let counter = a(.counter(center: CGPoint(x: 100, y: 100), number: 1))
        XCTAssertTrue(hit(CGPoint(x: 105, y: 100), counter))
        XCTAssertFalse(hit(CGPoint(x: 160, y: 100), counter))

        let redact = a(.redact(CGRect(x: 0, y: 0, width: 50, height: 20)))
        XCTAssertTrue(hit(CGPoint(x: 25, y: 10), redact))
    }

    func testUnknownNeverHits() {
        XCTAssertFalse(hit(.zero, a(.unknown(.null))))
    }

    func testTopmostWins() {
        let bottom = a(.rect(CGRect(x: 0, y: 0, width: 100, height: 100)), filled: true)
        let top = a(.rect(CGRect(x: 0, y: 0, width: 100, height: 100)), filled: true)
        XCTAssertEqual(AnnotationGeometry.hitTest(CGPoint(x: 50, y: 50), in: [bottom, top]), top.id)
    }

    func testToleranceScalesWithZoom() {
        let line = a(.line(from: .zero, to: CGPoint(x: 100, y: 0)), width: 2)
        XCTAssertNil(AnnotationGeometry.hitTest(CGPoint(x: 50, y: 10), in: [line]))
        // Thu nhỏ còn 1/2: mỗi điểm màn hình = 2 pixel nguồn, dung sai gấp đôi
        XCTAssertEqual(AnnotationGeometry.hitTest(CGPoint(x: 50, y: 10), in: [line], scale: 2), line.id)
    }

    func testBoundsIncludeStrokeWidth() {
        let b = AnnotationGeometry.bounds(of: a(.rect(CGRect(x: 10, y: 10, width: 100, height: 50)), width: 6))
        XCTAssertEqual(b, CGRect(x: 7, y: 7, width: 106, height: 56))
    }
}
