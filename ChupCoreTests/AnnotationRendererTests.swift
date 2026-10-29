import XCTest
@testable import ChupCore

final class AnnotationRendererTests: XCTestCase {
    typealias T = RenderTestSupport
    private let renderer = AnnotationRenderer()
    private let base = RenderTestSupport.solid(400, 300, gray: 0.5)

    private func doc(_ annotations: [Annotation]) -> AnnotationDocument {
        var d = AnnotationDocument(historyID: UUID(), canvasSize: CGSize(width: 400, height: 300))
        d.annotations = annotations
        return d
    }

    private func style(filled: Bool = false, shadow: Bool = false) -> AnnotationStyle {
        var s = AnnotationStyle()
        s.filled = filled
        s.shadow = shadow
        return s
    }

    func testHollowRect() throws {
        let out = try XCTUnwrap(renderer.render(doc([Annotation(kind: .rect(CGRect(x: 100, y: 100, width: 100, height: 60)), style: style())]), base: base))
        XCTAssertEqual(out.width, 400)
        XCTAssertTrue(T.isRed(T.pixel(out, 100, 130)), "\(T.pixel(out, 100, 130))")
        XCTAssertTrue(T.isGray(T.pixel(out, 150, 130)))
        XCTAssertTrue(T.isGray(T.pixel(out, 10, 10)))
    }

    func testFilledRect() throws {
        let out = try XCTUnwrap(renderer.render(doc([Annotation(kind: .rect(CGRect(x: 100, y: 100, width: 100, height: 60)), style: style(filled: true))]), base: base))
        XCTAssertTrue(T.isRed(T.pixel(out, 150, 130)))
    }

    func testArrow() throws {
        let out = try XCTUnwrap(renderer.render(doc([Annotation(kind: .arrow(from: CGPoint(x: 50, y: 150), to: CGPoint(x: 350, y: 150)), style: style())]), base: base))
        XCTAssertTrue(T.isRed(T.pixel(out, 200, 150)))
        XCTAssertTrue(T.isRed(T.pixel(out, 340, 150)), "đầu mũi tên")
        XCTAssertTrue(T.isGray(T.pixel(out, 200, 190)))
    }

    func testTopLeftOrigin() throws {
        // Khung ở góc trên-trái nguồn phải ở góc trên-trái ảnh ra
        let out = try XCTUnwrap(renderer.render(doc([Annotation(kind: .rect(CGRect(x: 0, y: 0, width: 40, height: 20)), style: style(filled: true))]), base: base))
        XCTAssertTrue(T.isRed(T.pixel(out, 5, 5)))
        XCTAssertTrue(T.isGray(T.pixel(out, 5, 295)))
    }

    func testCounter() throws {
        var s = style()
        s.fontSize = 40
        let out = try XCTUnwrap(renderer.render(doc([Annotation(kind: .counter(center: CGPoint(x: 200, y: 150), number: 1), style: s)]), base: base))
        XCTAssertTrue(T.isRed(T.pixel(out, 200 - 28, 150)), "trong hình tròn, ngoài chữ số")
        XCTAssertTrue(T.isGray(T.pixel(out, 200 - 40, 150)), "ngoài hình tròn (đường kính 64)")
    }

    func testCropAndRotateOutputSize() throws {
        var d = doc([])
        d.crop = CGRect(x: 100, y: 100, width: 100, height: 60)
        XCTAssertEqual(renderer.render(d, base: base)?.width, 100)
        XCTAssertEqual(renderer.render(d, base: base)?.height, 60)
        var r = doc([])
        r.rotation = .r90
        XCTAssertEqual(renderer.render(r, base: base)?.width, 300)
        XCTAssertEqual(renderer.render(r, base: base)?.height, 400)
    }

    func testRotatedRectMovesWithImage() throws {
        // Khung ở góc trên-trái; xoay 90° theo chiều kim đồng hồ thì nằm ở góc trên-phải
        var d = doc([Annotation(kind: .rect(CGRect(x: 0, y: 0, width: 40, height: 20)), style: style(filled: true))])
        d.rotation = .r90
        let out = try XCTUnwrap(renderer.render(d, base: base))
        XCTAssertTrue(T.isRed(T.pixel(out, 295, 5)))
        XCTAssertTrue(T.isGray(T.pixel(out, 5, 5)))
    }

    func testHighlightIsTranslucent() throws {
        let white = T.solid(200, 100, gray: 1)
        var d = AnnotationDocument(historyID: UUID(), canvasSize: CGSize(width: 200, height: 100))
        d.annotations = [Annotation(kind: .highlight([CGPoint(x: 20, y: 50), CGPoint(x: 180, y: 50)]), style: EditorTool.highlight.defaultStyle)]
        let p = T.pixel(try XCTUnwrap(renderer.render(d, base: white)), 100, 50)
        XCTAssertGreaterThan(p.r, 230)
        XCTAssertLessThan(p.b, 220, "có màu vàng")
        XCTAssertGreaterThan(p.b, 60, "không phải vàng đặc")
    }

    func testTextDrawsSomething() throws {
        var s = style()
        s.fontSize = 40
        s.textBackground = .solid
        let out = try XCTUnwrap(renderer.render(doc([Annotation(kind: .text(origin: CGPoint(x: 50, y: 50), string: "Lỗi"), style: s)]), base: base))
        // Nền chữ đặc màu đỏ ngay góc ô chữ
        XCTAssertTrue(T.isRed(T.pixel(out, 52, 52)))
    }

    // MARK: - Khối dịch

    private func translation(_ rect: CGRect, bg: RGBA = RGBA(r: 1, g: 1, b: 0, a: 1)) -> Annotation {
        Annotation(kind: .translation(TranslationBlock(rect: rect, original: "Hello", translated: "Xin chào",
                                                       background: bg, lineHeight: 40)), style: AnnotationStyle())
    }

    func testTranslationCoversOriginal() throws {
        let out = try XCTUnwrap(renderer.render(doc([translation(CGRect(x: 50, y: 50, width: 300, height: 60))]), base: base))
        let p = T.pixel(out, 52, 107)                 // góc dưới-trái trong ô: chỉ có nền
        XCTAssertEqual(p.r, 255, accuracy: 2); XCTAssertEqual(p.g, 255, accuracy: 2); XCTAssertEqual(p.b, 0, accuracy: 2)
        XCTAssertEqual(T.pixel(out, 20, 20).r, T.pixel(base, 20, 20).r)   // ngoài ô giữ nguyên
        // Có chữ (pixel tối) bên trong ô.
        let dark = (50..<350).contains { x in (50..<110).contains { y in T.pixel(out, x, y).r < 80 } }
        XCTAssertTrue(dark)
    }

    func testHiddenTranslationMatchesNoBlock() throws {
        var d = doc([translation(CGRect(x: 50, y: 50, width: 300, height: 60))])
        d.showTranslation = false
        let hidden = try XCTUnwrap(renderer.render(d, base: base))
        let plain = try XCTUnwrap(renderer.render(doc([]), base: base))
        XCTAssertEqual(T.pixel(hidden, 100, 80).r, T.pixel(plain, 100, 80).r)
        XCTAssertEqual(T.pixel(hidden, 52, 107).b, T.pixel(plain, 52, 107).b)
    }

    func testAnnotationAfterTranslationDrawsOnTop() throws {
        var red = style(filled: true)
        red.color = .red
        let out = try XCTUnwrap(renderer.render(doc([translation(CGRect(x: 50, y: 50, width: 300, height: 60)),
                                                     Annotation(kind: .rect(CGRect(x: 40, y: 90, width: 30, height: 30)), style: red)]),
                                                base: base))
        XCTAssertGreaterThan(T.pixel(out, 55, 105).r, 200)
        XCTAssertLessThan(T.pixel(out, 55, 105).g, 100)
    }
}
