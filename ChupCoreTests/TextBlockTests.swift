import CoreGraphics
@testable import ChupCore
import XCTest

final class TextBlockTests: XCTestCase {
    private func line(_ t: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat = 40) -> RecognizedLine {
        RecognizedLine(text: t, rect: CGRect(x: x, y: y, width: w, height: h), confidence: 1)
    }

    func testParagraphMerges() {
        let blocks = TextBlockGrouper.group([
            line("Do you want to save", 80, 200, 700),
            line("the changes you made", 80, 252, 650),
            line("before closing", 80, 304, 400),
        ])
        XCTAssertEqual(blocks.count, 1)
        XCTAssertEqual(blocks[0].text, "Do you want to save the changes you made before closing")
        XCTAssertEqual(blocks[0].rect, CGRect(x: 80, y: 200, width: 700, height: 144))
        XCTAssertEqual(blocks[0].lineHeight, 40)
    }

    func testTwoColumnsSplit() {
        let blocks = TextBlockGrouper.group([
            line("Right column starts", 700, 100, 300), line("Left column starts", 50, 100, 300),
            line("and continues", 50, 150, 300), line("and goes on", 700, 150, 300),
        ])
        XCTAssertEqual(blocks.map(\.text), ["Left column starts and continues", "Right column starts and goes on"])
    }

    func testSettingRowsSplit() {
        let blocks = TextBlockGrouper.group([
            line("Shadow quality: High", 80, 100, 400), line("Vertical sync: Off", 80, 150, 360),
        ])
        XCTAssertEqual(blocks.map(\.text), ["Shadow quality: High", "Vertical sync: Off"])
    }

    func testStackedButtonsSplit() {
        let blocks = TextBlockGrouper.group([line("Save", 80, 100, 120), line("Cancel", 80, 150, 140)])
        XCTAssertEqual(blocks.map(\.text), ["Save", "Cancel"])
    }

    func testShortWrappedLineStillMerges() {
        let blocks = TextBlockGrouper.group([line("Do you", 80, 100, 160), line("want to save?", 80, 150, 300)])
        XCTAssertEqual(blocks.map(\.text), ["Do you want to save?"])
    }

    func testTitleSplitsFromBody() {
        let blocks = TextBlockGrouper.group([
            line("Big Title", 80, 100, 400, 80),
            line("Body text here", 80, 190, 500, 40),
        ])
        XCTAssertEqual(blocks.map(\.text), ["Big Title", "Body text here"])
    }

    func testFarLinesSplitAndReadingOrder() {
        let blocks = TextBlockGrouper.group([
            line("Cancel", 80, 450, 120), line("Header", 80, 60, 300),
        ])
        XCTAssertEqual(blocks.map(\.text), ["Header", "Cancel"])
    }

    func testSentenceEndKeepsNewline() {
        let blocks = TextBlockGrouper.group([line("First sentence.", 80, 100, 500), line("Second one", 80, 150, 450)])
        XCTAssertEqual(blocks.map(\.text), ["First sentence.\nSecond one"])
    }

    // MARK: - TextFit

    func testShortTextCappedByLineHeight() {
        let s = TextFit.fontSize(for: "OK", in: CGSize(width: 800, height: 400), lineHeight: 40)
        XCTAssertLessThanOrEqual(s, 48)
        XCTAssertGreaterThan(s, 30)
    }

    func testLongTextShrinksToFit() {
        let text = String(repeating: "Một đoạn văn bản dài cần co lại. ", count: 6)
        let box = CGSize(width: 400, height: 80)
        let s = TextFit.fontSize(for: text, in: box, lineHeight: 40)
        XCTAssertGreaterThanOrEqual(s, TextFit.minimum)
        XCTAssertLessThan(s, 40)
        let measured = TextLayout.size(of: text, fontSize: s, maxWidth: box.width - 2 * TextFit.padding(for: s))
        XCTAssertLessThanOrEqual(measured.height, box.height)
    }

    func testNeverBelowMinimum() {
        XCTAssertEqual(TextFit.fontSize(for: String(repeating: "x ", count: 500), in: CGSize(width: 50, height: 10), lineHeight: 10),
                       TextFit.minimum)
    }

    // MARK: - Màu nền

    func testBackgroundOfWhiteWithBlackText() {
        let ctx = RenderTestSupport.context(200, 100)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
        ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fill(CGRect(x: 60, y: 40, width: 80, height: 20))
        let snap = BitmapSnapshot(ctx.makeImage()!)
        let c = BackgroundSampler.color(around: CGRect(x: 55, y: 35, width: 90, height: 30), in: snap)
        XCTAssertEqual(c.r, 1, accuracy: 0.01); XCTAssertEqual(c.g, 1, accuracy: 0.01); XCTAssertEqual(c.b, 1, accuracy: 0.01)
    }

    func testBackgroundAtImageEdge() {
        let snap = BitmapSnapshot(RenderTestSupport.solid(50, 50, gray: 0.2))
        let c = BackgroundSampler.color(around: CGRect(x: -10, y: -10, width: 80, height: 80), in: snap)
        XCTAssertEqual(c.r, 0.2, accuracy: 0.02)
    }

    func testContrast() {
        XCTAssertEqual(AnnotationRenderer.contrastingText(on: .white), CGColor(gray: 0, alpha: 1))
        XCTAssertEqual(AnnotationRenderer.contrastingText(on: RGBA(r: 0.05, g: 0.1, b: 0.4, a: 1)), CGColor(gray: 1, alpha: 1))
    }
}

final class TranslationLayoutTests: XCTestCase {
    private let canvas = CGSize(width: 1400, height: 760)

    func testSingleLineGrowsRightToFit() {
        let r = CGRect(x: 80, y: 30, width: 480, height: 70)
        let out = TranslationLayout.expanded(r, text: "Những thay đổi chưa được lưu", lineHeight: 70, lineCount: 1, others: [], canvas: canvas)
        XCTAssertEqual(out.minX, r.minX)
        XCTAssertEqual(out.height, r.height)
        XCTAssertGreaterThan(out.width, r.width)
        XCTAssertLessThanOrEqual(out.maxX, canvas.width - 4)
    }

    func testStopsBeforeNeighbour() {
        let r = CGRect(x: 80, y: 30, width: 200, height: 40)
        let neighbour = CGRect(x: 320, y: 25, width: 100, height: 40)
        let out = TranslationLayout.expanded(r, text: String(repeating: "chữ dài ", count: 10), lineHeight: 40, lineCount: 1,
                                             others: [neighbour], canvas: canvas)
        XCTAssertLessThanOrEqual(out.maxX, neighbour.minX - 8)
    }

    func testFittingTextAndMultiLineUnchanged() {
        let r = CGRect(x: 80, y: 30, width: 600, height: 40)
        XCTAssertEqual(TranslationLayout.expanded(r, text: "Lưu", lineHeight: 40, lineCount: 1, others: [], canvas: canvas), r)
        XCTAssertEqual(TranslationLayout.expanded(r, text: String(repeating: "dài ", count: 50), lineHeight: 40, lineCount: 2,
                                                  others: [], canvas: canvas), r)
    }
}
