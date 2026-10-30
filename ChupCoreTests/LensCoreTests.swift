import XCTest
import Carbon
@testable import ChupCore

/// Ảnh nền xám có các vạch đen (giả lập dòng chữ) để thử phát hiện thay đổi và vùng đồng màu.
private func page(_ w: Int, _ h: Int, gray: CGFloat = 1, bars: [CGRect] = [], noise: Bool = false) -> BitmapSnapshot {
    let ctx = RenderTestSupport.context(w, h)
    ctx.setFillColor(CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    if noise {
        // Nhiễu ±1 mức xám theo bàn cờ 1 px.
        let d = 1.0 / 255
        for y in 0..<h { for x in 0..<w where (x + y) % 2 == 0 {
            let g = gray - d
            ctx.setFillColor(CGColor(srgbRed: g, green: g, blue: g, alpha: 1))
            ctx.fill(CGRect(x: x, y: h - 1 - y, width: 1, height: 1))
        } }
    }
    ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
    // Toạ độ vạch theo gốc trên-trái.
    for b in bars { ctx.fill(CGRect(x: b.minX, y: CGFloat(h) - b.maxY, width: b.width, height: b.height)) }
    return BitmapSnapshot(ctx.makeImage()!)
}

final class ChangeDetectorTests: XCTestCase {
    func testSameImageIsSame() {
        var d = ChangeDetector()
        let a = page(320, 200, bars: [CGRect(x: 20, y: 20, width: 200, height: 16)])
        XCTAssertEqual(d.feed(a), .same)          // ảnh đầu chỉ làm mốc
        XCTAssertEqual(d.feed(a), .same)
    }

    func testNewLineIsChangeThenSettles() {
        var d = ChangeDetector()
        let a = page(320, 200, bars: [CGRect(x: 20, y: 20, width: 200, height: 16)])
        let b = page(320, 200, bars: [CGRect(x: 20, y: 20, width: 200, height: 16), CGRect(x: 20, y: 60, width: 260, height: 16)])
        _ = d.feed(a)
        XCTAssertEqual(d.feed(b), .changed)
        XCTAssertEqual(d.feed(b), .settled)
        XCTAssertEqual(d.feed(b), .same)
    }

    func testKeepsChangingUntilStill() {
        var d = ChangeDetector()
        _ = d.feed(page(320, 200))
        XCTAssertEqual(d.feed(page(320, 200, bars: [CGRect(x: 0, y: 0, width: 160, height: 40)])), .changed)
        XCTAssertEqual(d.feed(page(320, 200, bars: [CGRect(x: 0, y: 0, width: 320, height: 40)])), .changed)
        XCTAssertEqual(d.feed(page(320, 200, bars: [CGRect(x: 0, y: 0, width: 320, height: 40)])), .settled)
    }

    func testSlightNoiseIsSame() {
        var d = ChangeDetector()
        _ = d.feed(page(320, 200, gray: 0.5))
        XCTAssertEqual(d.feed(page(320, 200, gray: 0.5, noise: true)), .same)
    }

    func testSmallTextChangeInLargeAreaIsChange() {
        // Đổi một chữ ngắn trong vùng lớn (như một dòng thoại trong game) vẫn phải nhận ra.
        var d = ChangeDetector()
        _ = d.feed(page(1440, 840, bars: [CGRect(x: 60, y: 100, width: 300, height: 30)]))
        XCTAssertEqual(d.feed(page(1440, 840, bars: [CGRect(x: 60, y: 100, width: 300, height: 30), CGRect(x: 60, y: 480, width: 90, height: 24)])),
                       .changed)
    }

    func testSizeChangeIsChange() {
        var d = ChangeDetector()
        _ = d.feed(page(320, 200))
        XCTAssertEqual(d.feed(page(300, 200, gray: 0)), .changed)
    }
}

final class UniformTests: XCTestCase {
    func testPlainAreaIsUniform() {
        let s = page(200, 100)
        XCTAssertTrue(BackgroundSampler.isUniform(CGRect(x: 10, y: 10, width: 100, height: 40), in: s))
    }

    func testAreaWithTextIsNot() {
        let s = page(200, 100, bars: [CGRect(x: 30, y: 20, width: 60, height: 10)])
        XCTAssertFalse(BackgroundSampler.isUniform(CGRect(x: 10, y: 10, width: 100, height: 40), in: s))
    }

    func testEdgeAndOutside() {
        let s = page(200, 100)
        XCTAssertTrue(BackgroundSampler.isUniform(CGRect(x: 150, y: 80, width: 100, height: 100), in: s))
        XCTAssertFalse(BackgroundSampler.isUniform(CGRect(x: 300, y: 300, width: 10, height: 10), in: s))
    }
}

final class ExpandDownTests: XCTestCase {
    private let long = String(repeating: "Đây là một câu tiếng Việt khá dài để thử. ", count: 6)

    func testFittingTextUnchanged() {
        let s = page(600, 400)
        let r = CGRect(x: 20, y: 20, width: 500, height: 60)
        XCTAssertEqual(TranslationLayout.expandedDown(r, text: "Ngắn", lineHeight: 20, others: [], snap: s, background: .white), r)
    }

    func testGrowsIntoPlainBackground() {
        let s = page(600, 400)
        let r = CGRect(x: 20, y: 20, width: 400, height: 60)
        let out = TranslationLayout.expandedDown(r, text: long, lineHeight: 20, others: [], snap: s, background: .white)
        XCTAssertEqual(out.minY, r.minY)
        XCTAssertEqual(out.width, r.width)
        XCTAssertGreaterThan(out.height, r.height)
        XCTAssertGreaterThanOrEqual(TextFit.fontSize(for: long, in: out.size, lineHeight: 20), 15)
    }

    func testStopsBeforeNextBlock() {
        let s = page(600, 400)
        let r = CGRect(x: 20, y: 20, width: 400, height: 60)
        let next = CGRect(x: 20, y: 100, width: 400, height: 40)
        let out = TranslationLayout.expandedDown(r, text: long, lineHeight: 20, others: [next], snap: s, background: .white)
        XCTAssertLessThanOrEqual(out.maxY, next.minY - 4)
    }

    func testStopsAtImageEdge() {
        let s = page(600, 100)
        let r = CGRect(x: 20, y: 20, width: 400, height: 60)
        let out = TranslationLayout.expandedDown(r, text: long, lineHeight: 20, others: [], snap: s, background: .white)
        XCTAssertLessThanOrEqual(out.maxY, 100)
    }

    func testDoesNotCoverTextBelow() {
        let s = page(600, 400, bars: [CGRect(x: 40, y: 84, width: 300, height: 12)])
        let r = CGRect(x: 20, y: 20, width: 400, height: 60)
        XCTAssertEqual(TranslationLayout.expandedDown(r, text: long, lineHeight: 20, others: [], snap: s, background: .white), r)
    }

    func testDifferentColourBelowStops() {
        let s = page(600, 400, gray: 0.2)
        let r = CGRect(x: 20, y: 20, width: 400, height: 60)
        XCTAssertEqual(TranslationLayout.expandedDown(r, text: long, lineHeight: 20, others: [], snap: s, background: .white), r)
    }
}

final class LensSelectionTests: XCTestCase {
    func testDragForwardAndBackward() {
        var s = LensSelection()
        s.begin(2)
        s.extend(to: 4)
        XCTAssertEqual(s.indices, [2, 3, 4])
        s.extend(to: 0)
        XCTAssertEqual(s.indices, [0, 1, 2])
    }

    func testSelectAndClear() {
        var s = LensSelection()
        s.begin(1); s.extend(to: 3)
        s.select(5)
        XCTAssertEqual(s.indices, [5])
        s.clear()
        XCTAssertTrue(s.indices.isEmpty)
        s.extend(to: 2)                         // chưa bắt đầu thì không chọn gì
        XCTAssertTrue(s.indices.isEmpty)
    }
}

final class TranslationCacheTests: XCTestCase {
    func testHitMissAndPairs() {
        var c = TranslationCache()
        c[source: "en", target: "vi", text: "Save"] = "Lưu"
        XCTAssertEqual(c[source: "en", target: "vi", text: "Save"], "Lưu")
        XCTAssertNil(c[source: "en", target: "ja", text: "Save"])
        XCTAssertNil(c[source: nil, target: "vi", text: "Save"])
        XCTAssertNil(c[source: "en", target: "vi", text: "Open"])
    }

    func testEvictsLeastRecentlyUsed() {
        var c = TranslationCache(limit: 3)
        for t in ["a", "b", "c"] { c[source: "en", target: "vi", text: t] = t.uppercased() }
        _ = c[source: "en", target: "vi", text: "a"]          // a mới dùng lại
        c[source: "en", target: "vi", text: "d"] = "D"
        XCTAssertNil(c[source: "en", target: "vi", text: "b"])
        XCTAssertEqual(c[source: "en", target: "vi", text: "a"], "A")
        XCTAssertEqual(c[source: "en", target: "vi", text: "d"], "D")
        XCTAssertEqual(c.count, 3)
    }
}

final class LensKeyTests: XCTestCase {
    func testLensCombo() {
        XCTAssertEqual(KeyCombo.lens, KeyCombo(keyCode: UInt32(kVK_ANSI_2), modifiers: UInt32(cmdKey | shiftKey)))
    }
}
