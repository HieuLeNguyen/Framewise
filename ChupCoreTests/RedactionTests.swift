import XCTest
@testable import ChupCore

final class RedactionTests: XCTestCase {
    typealias T = RenderTestSupport
    private let base = RenderTestSupport.checker(240, 160, cell: 2)
    private let region = CGRect(x: 40, y: 40, width: 120, height: 60)

    private func render(_ mode: RedactMode, renderer: AnnotationRenderer = AnnotationRenderer()) throws -> CGImage {
        var s = EditorTool.redact.defaultStyle
        s.redactMode = mode
        var d = AnnotationDocument(historyID: UUID(), canvasSize: CGSize(width: 240, height: 160))
        d.annotations = [Annotation(kind: .redact(region), style: s)]
        return try XCTUnwrap(renderer.render(d, base: base))
    }

    private func luminances(_ img: CGImage, in r: CGRect) -> [Double] {
        var out: [Double] = []
        for y in Int(r.minY)..<Int(r.maxY) {
            for x in Int(r.minX)..<Int(r.maxX) {
                let p = T.pixel(img, x, y)
                out.append(Double(p.r + p.g + p.b) / 3)
            }
        }
        return out
    }

    private func stddev(_ v: [Double]) -> Double {
        let m = v.reduce(0, +) / Double(v.count)
        return (v.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(v.count)).squareRoot()
    }

    func testSolidIsBlack() throws {
        let out = try render(.solid)
        for (x, y) in [(40, 40), (100, 70), (159, 99)] {
            let p = T.pixel(out, x, y)
            XCTAssertTrue(p.r < 5 && p.g < 5 && p.b < 5, "\(x),\(y): \(p)")
        }
    }

    func testPixelateCellsAreUniformAndDiffer() throws {
        let out = try render(.pixelate)
        let cell = luminances(out, in: CGRect(x: 40, y: 40, width: 12, height: 12))
        XCTAssertLessThan(stddev(cell), 1.0)
        XCTAssertGreaterThan(stddev(luminances(base, in: CGRect(x: 40, y: 40, width: 12, height: 12))), 100)
    }

    func testBlurFlattensRegion() throws {
        let out = try render(.blur)
        let before = stddev(luminances(base, in: region.insetBy(dx: 10, dy: 10)))
        let after = stddev(luminances(out, in: region.insetBy(dx: 10, dy: 10)))
        XCTAssertLessThan(after, before * 0.1)
        // Mép vùng không bị trong suốt
        XCTAssertEqual(T.pixel(out, 40, 40).a, 255)
    }

    func testOutsideRegionUnchanged() throws {
        for mode in [RedactMode.pixelate, .blur, .solid] {
            let out = try render(mode)
            for (x, y) in [(10, 10), (39, 39), (161, 101), (230, 150)] {
                let a = T.pixel(out, x, y), b = T.pixel(base, x, y)
                XCTAssertEqual(a.r, b.r, "\(mode) \(x),\(y)")
            }
        }
    }

    func testFilterIsCached() throws {
        let renderer = AnnotationRenderer()
        _ = try render(.blur, renderer: renderer)
        _ = try render(.blur, renderer: renderer)
        XCTAssertEqual(renderer.redactComputeCount, 1)
    }
}
