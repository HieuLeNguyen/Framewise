import XCTest
@testable import ChupCore

final class HandleTests: XCTestCase {
    private func rect(_ r: CGRect) -> Annotation { Annotation(kind: .rect(r), style: AnnotationStyle()) }

    private func rectOf(_ a: Annotation) -> CGRect? {
        if case let .rect(r) = a.kind { return r }
        return nil
    }

    func testHandlesOfRectAndArrow() {
        let h = AnnotationGeometry.handles(of: rect(CGRect(x: 0, y: 0, width: 100, height: 50)))
        XCTAssertEqual(h.count, 8)
        XCTAssertEqual(h[.bottomRight], CGPoint(x: 100, y: 50))
        XCTAssertEqual(h[.top], CGPoint(x: 50, y: 0))
        let arrow = Annotation(kind: .arrow(from: .zero, to: CGPoint(x: 9, y: 9)), style: AnnotationStyle())
        XCTAssertEqual(AnnotationGeometry.handles(of: arrow), [.start: .zero, .end: CGPoint(x: 9, y: 9)])
        let pen = Annotation(kind: .pen([.zero]), style: AnnotationStyle())
        XCTAssertTrue(AnnotationGeometry.handles(of: pen).isEmpty)
    }

    func testResizeCorner() {
        let r = AnnotationGeometry.resizing(rect(CGRect(x: 0, y: 0, width: 100, height: 50)), handle: .bottomRight,
                                            to: CGPoint(x: 150, y: 80), constrain: false)
        XCTAssertEqual(rectOf(r), CGRect(x: 0, y: 0, width: 150, height: 80))
    }

    func testResizePastOppositeCornerNormalizes() {
        let r = AnnotationGeometry.resizing(rect(CGRect(x: 0, y: 0, width: 100, height: 50)), handle: .topLeft,
                                            to: CGPoint(x: 130, y: 70), constrain: false)
        XCTAssertEqual(rectOf(r), CGRect(x: 100, y: 50, width: 30, height: 20))
    }

    func testResizeEdgeChangesOneSide() {
        let r = AnnotationGeometry.resizing(rect(CGRect(x: 0, y: 0, width: 100, height: 50)), handle: .top,
                                            to: CGPoint(x: 999, y: -20), constrain: false)
        XCTAssertEqual(rectOf(r), CGRect(x: 0, y: -20, width: 100, height: 70))
    }

    func testResizeConstrainedKeepsAspect() {
        let r = AnnotationGeometry.resizing(rect(CGRect(x: 0, y: 0, width: 100, height: 50)), handle: .bottomRight,
                                            to: CGPoint(x: 300, y: 60), constrain: true)
        XCTAssertEqual(rectOf(r), CGRect(x: 0, y: 0, width: 300, height: 150))
    }

    func testResizeArrowEnd() {
        let arrow = Annotation(kind: .arrow(from: .zero, to: CGPoint(x: 10, y: 0)), style: AnnotationStyle())
        let r = AnnotationGeometry.resizing(arrow, handle: .end, to: CGPoint(x: 50, y: 40), constrain: false)
        XCTAssertEqual(r.kind, .arrow(from: .zero, to: CGPoint(x: 50, y: 40)))
    }

    func testMovedShiftsAllPoints() {
        let pen = Annotation(kind: .pen([.zero, CGPoint(x: 1, y: 2)]), style: AnnotationStyle())
        XCTAssertEqual(AnnotationGeometry.moved(pen, by: CGVector(dx: 10, dy: -5)).kind,
                       .pen([CGPoint(x: 10, y: -5), CGPoint(x: 11, y: -3)]))
        let text = Annotation(kind: .text(origin: .zero, string: "a"), style: AnnotationStyle())
        XCTAssertEqual(AnnotationGeometry.moved(text, by: CGVector(dx: 3, dy: 4)).kind, .text(origin: CGPoint(x: 3, y: 4), string: "a"))
    }

    func testSnap45() {
        let a = AnnotationGeometry.snap45(from: .zero, to: CGPoint(x: 100, y: 10))
        XCTAssertEqual(a.x, (100.0 * 100 + 100).squareRoot(), accuracy: 1e-9)
        XCTAssertEqual(a.y, 0, accuracy: 1e-9)
        let b = AnnotationGeometry.snap45(from: .zero, to: CGPoint(x: 70, y: 72))
        XCTAssertEqual(b.x, b.y, accuracy: 1e-9)
        XCTAssertEqual(hypot(b.x, b.y), hypot(70, 72), accuracy: 1e-9)
    }

    func testSquare() {
        XCTAssertEqual(AnnotationGeometry.square(from: CGPoint(x: 10, y: 10), to: CGPoint(x: -20, y: 15)),
                       CGRect(x: -20, y: 10, width: 30, height: 30))
    }

    func testRenumbered() {
        func counter(_ n: Int) -> Annotation { Annotation(kind: .counter(center: .zero, number: n), style: AnnotationStyle()) }
        let other = rect(.zero)
        let list = [counter(1), other, counter(3)]
        let numbers = AnnotationGeometry.renumbered(list).compactMap { a -> Int? in
            if case let .counter(_, n) = a.kind { return n }
            return nil
        }
        XCTAssertEqual(numbers, [1, 2])
        XCTAssertEqual(AnnotationGeometry.renumbered(list)[1], other)
    }
}
