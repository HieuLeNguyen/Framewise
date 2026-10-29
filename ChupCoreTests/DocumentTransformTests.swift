import XCTest
@testable import ChupCore

final class DocumentTransformTests: XCTestCase {
    private let size = CGSize(width: 400, height: 300)

    private func t(crop: CGRect? = nil, _ r: Rotation = .r0, h: Bool = false, v: Bool = false) -> DocumentTransform {
        DocumentTransform(canvasSize: size, crop: crop, rotation: r, flipH: h, flipV: v)
    }

    func testIdentity() {
        let x = t()
        XCTAssertEqual(x.outputSize, size)
        XCTAssertEqual(x.toOutput(CGPoint(x: 12, y: 34)), CGPoint(x: 12, y: 34))
    }

    func testCrop() {
        let x = t(crop: CGRect(x: 100, y: 50, width: 200, height: 100))
        XCTAssertEqual(x.outputSize, CGSize(width: 200, height: 100))
        XCTAssertEqual(x.toOutput(CGPoint(x: 100, y: 50)), .zero)
    }

    func testRotate90() {
        let x = t(.r90)
        XCTAssertEqual(x.outputSize, CGSize(width: 300, height: 400))
        XCTAssertEqual(x.toOutput(.zero), CGPoint(x: 300, y: 0))
        XCTAssertEqual(x.toOutput(CGPoint(x: 0, y: 300)), .zero)
    }

    func testRotate180And270() {
        XCTAssertEqual(t(.r180).toOutput(.zero), CGPoint(x: 400, y: 300))
        XCTAssertEqual(t(.r270).outputSize, CGSize(width: 300, height: 400))
        XCTAssertEqual(t(.r270).toOutput(.zero), CGPoint(x: 0, y: 400))
    }

    func testFlip() {
        XCTAssertEqual(t(h: true).toOutput(CGPoint(x: 10, y: 20)), CGPoint(x: 390, y: 20))
        XCTAssertEqual(t(v: true).toOutput(CGPoint(x: 10, y: 20)), CGPoint(x: 10, y: 280))
    }

    func testInverseAndAffineAgreeForAllCombinations() {
        let crops: [CGRect?] = [nil, CGRect(x: 30, y: 40, width: 250, height: 120)]
        let points = [CGPoint(x: 31, y: 41), CGPoint(x: 100, y: 77), CGPoint(x: 279, y: 159)]
        for crop in crops {
            for r in [Rotation.r0, .r90, .r180, .r270] {
                for h in [false, true] {
                    for v in [false, true] {
                        let x = t(crop: crop, r, h: h, v: v)
                        for p in points {
                            let o = x.toOutput(p)
                            let back = x.toSource(o)
                            XCTAssertEqual(back.x, p.x, accuracy: 1e-9)
                            XCTAssertEqual(back.y, p.y, accuracy: 1e-9)
                            let a = p.applying(x.affine)
                            XCTAssertEqual(a.x, o.x, accuracy: 1e-9)
                            XCTAssertEqual(a.y, o.y, accuracy: 1e-9)
                        }
                    }
                }
            }
        }
    }
}
