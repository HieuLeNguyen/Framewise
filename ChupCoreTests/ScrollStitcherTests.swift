import XCTest
@testable import ChupCore

/// Trang giả: mỗi hàng 64 mẫu. Mỗi khung mang theo "danh tính" từng hàng (hàng nào của trang, của header
/// hay footer) để ghép lại theo các bước trả về rồi so với trang gốc, không phụ thuộc nhiễu.
private struct Page {
    var rows: [[UInt8]]

    /// Hàng giả ngẫu nhiên, không lặp.
    static func random(_ count: Int, seed: UInt64 = 1, samples: Int = 64) -> Page {
        var rng = SplitMix(seed)
        return Page(rows: (0..<count).map { _ in (0..<samples).map { _ in UInt8.random(in: 0...255, using: &rng) } })
    }

    /// Văn bản lặp lại sau mỗi 260 hàng, chỉ khác "số dòng" ở 8 mẫu đầu (trên 512) — như log hay code lặp.
    static func nearPeriodic(_ count: Int) -> Page {
        let base = darkText(260, samples: 512)
        return Page(rows: (0..<count).map { y in
            var row = base.rows[y % 260]
            if y % 17 < 11 {
                var rng = SplitMix(UInt64(y / 17) &+ 77)
                for i in 0..<8 { row[i] = Int.random(in: 0..<2, using: &rng) == 0 ? 0 : 220 }
            }
            return row
        })
    }

    /// Chữ sáng thưa trên nền tối (TextEdit chế độ tối): cứ 17 hàng có một dòng chữ cao 11 hàng,
    /// dài ngẫu nhiên; trong dòng, mẫu là nét chữ (200) với xác suất 30 %, còn lại là nền (0).
    static func darkText(_ count: Int, seed: UInt64 = 3, samples: Int = 64) -> Page {
        var rng = SplitMix(seed)
        var length = 0
        return Page(rows: (0..<count).map { y in
            if y % 17 == 0 { length = Int.random(in: samples / 3...samples, using: &rng) }
            guard y % 17 < 11 else { return [UInt8](repeating: 0, count: samples) }
            return (0..<samples).map { i in i < length && Int.random(in: 0..<10, using: &rng) < 3 ? 200 : 0 }
        })
    }

    /// Kiểu văn bản: nền trắng, cứ 30 hàng có một dòng chữ cao 12 hàng.
    static func text(_ count: Int, seed: UInt64 = 2) -> Page {
        var rng = SplitMix(seed)
        return Page(rows: (0..<count).map { y in
            y % 30 < 12 ? (0..<64).map { _ in UInt8.random(in: 0...255, using: &rng) } : [UInt8](repeating: 255, count: 64)
        })
    }
}

private struct Frame {
    var sig: RowSignature
    /// ≥ 0: hàng của trang; −1−k: hàng k của header; −1000−k: hàng k của footer.
    var ids: [Int]
}

/// Khung cao `height` hàng: header cố định, rồi trang từ hàng `offset`, rồi footer cố định.
private func frame(_ page: Page, at offset: Int, height: Int = 800, header: Int = 0, footer: Int = 0,
                   noise: Int = 0, seed: UInt64 = 0) -> Frame {
    var rng = SplitMix(seed &+ UInt64(offset) &* 31)
    var values: [UInt8] = []
    var ids: [Int] = []
    let fixed = Page.random(header + footer, seed: 999, samples: page.rows[0].count)
    for y in 0..<height {
        let row: [UInt8]
        if y < header {
            row = fixed.rows[y]; ids.append(-1 - y)
        } else if y >= height - footer {
            let k = y - (height - footer)
            row = fixed.rows[header + k]; ids.append(-1000 - k)
        } else {
            let p = offset + y - header
            row = page.rows[p]; ids.append(p)
        }
        values += row.map { v in
            guard noise > 0 else { return v }
            return UInt8(clamping: Int(v) + Int.random(in: -noise...noise, using: &rng))
        }
    }
    return Frame(sig: RowSignature(rows: height, samples: page.rows[0].count, values: values), ids: ids)
}

/// Ghép theo đúng quy tắc của spec 3.2: khung đầu [0, rows − F), các dải, chân của khung nối cuối.
private func rebuild(_ frames: [Frame], _ steps: [StitchStep], footer: Int) -> [Int] {
    guard let first = frames.first else { return [] }
    let n = first.ids.count
    var out = Array(first.ids[0..<(n - footer)])
    var last = first
    for (f, step) in zip(frames, steps) {
        if case .appended(_, let rows) = step {
            out += f.ids[rows]
            last = f
        }
    }
    return out + last.ids[(n - footer)..<n]
}

private func expected(from start: Int, through end: Int, header: Int = 0, footer: Int = 0) -> [Int] {
    (0..<header).map { -1 - $0 } + Array(start..<end) + (0..<footer).map { -1000 - $0 }
}

final class ScrollStitcherTests: XCTestCase {
    private func run(_ frames: [Frame], tuning: ScrollTuning = .init()) -> (ScrollStitcher, [StitchStep]) {
        let stitcher = ScrollStitcher(tuning: tuning)
        return (stitcher, frames.map { stitcher.add($0.sig) })
    }

    func testFirstFrame() {
        let (s, steps) = run([frame(.random(1000), at: 0)])
        XCTAssertEqual(steps, [.first])
        XCTAssertEqual(s.totalHeight, 800)
    }

    func testSteadyScroll() {
        let page = Page.random(3000)
        let frames = stride(from: 0, through: 1000, by: 100).map { frame(page, at: $0) }
        let (s, steps) = run(frames)
        XCTAssertEqual(steps.dropFirst().filter { if case .appended(100, _) = $0 { true } else { false } }.count, 10)
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter), expected(from: 0, through: 1800))
        XCTAssertEqual(s.totalHeight, 1800)
    }

    func testVaryingOffsets() {
        let page = Page.random(3000)
        var offset = 0
        var frames = [frame(page, at: 0)]
        for dy in [1, 37, 300, 640, 5] {
            offset += dy
            frames.append(frame(page, at: offset))
        }
        let (s, steps) = run(frames)
        XCTAssertEqual(steps.map(\.dy), [nil, 1, 37, 300, 640, 5])
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter), expected(from: 0, through: offset + 800))
    }

    func testStickyHeaderAndFooterAppearOnce() {
        let page = Page.random(3000)
        let frames = stride(from: 0, through: 900, by: 150).map { frame(page, at: $0, header: 60, footer: 40) }
        let (s, steps) = run(frames)
        XCTAssertEqual(s.stickyHeader, 60)
        XCTAssertEqual(s.stickyFooter, 40)
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter),
                       expected(from: 0, through: 900 + 700, header: 60, footer: 40))
        XCTAssertEqual(s.totalHeight, 800 + 900)
    }

    func testOverestimatedHeaderOnWhiteTopStillRebuilds() {
        // Đầu trang trắng 200 hàng: lần cuộn đầu tưởng là header, ảnh vẫn phải đúng.
        var page = Page.text(3000)
        for y in 0..<200 { page.rows[y] = [UInt8](repeating: 255, count: 64) }
        let frames = stride(from: 0, through: 600, by: 60).map { frame(page, at: $0) }
        let (s, steps) = run(frames)
        XCTAssertGreaterThan(s.stickyHeader, 0)
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter), expected(from: 0, through: 1400))
    }

    func testTextLikePage() {
        let page = Page.text(4000)
        var offset = 0
        var frames = [frame(page, at: 0, header: 44)]
        for dy in [90, 37, 213, 400, 13] {
            offset += dy
            frames.append(frame(page, at: offset, header: 44))
        }
        let (s, steps) = run(frames)
        XCTAssertEqual(steps.map(\.dy), [nil, 90, 37, 213, 400, 13])
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter),
                       expected(from: 0, through: offset + 756, header: 44))
    }

    func testSparseDarkTextJumpIsNoMatch() {
        // Nhảy quá phần chồng nhau trên trang chữ thưa nền tối: không được ghép nhầm vào chỗ "na ná".
        let page = Page.darkText(6000)
        let offsets = [0, 300, 2400, 2500, 1900, 600, 700]
        let frames = offsets.map { frame(page, at: $0) }
        let (s, steps) = run(frames)
        XCTAssertEqual(steps[1].dy, 300)
        XCTAssertEqual(Array(steps[2...4]), [.noMatch, .noMatch, .noMatch])
        XCTAssertEqual(steps[5].dy, 300)
        XCTAssertEqual(steps[6].dy, 100)
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter), expected(from: 0, through: 700 + 800))
    }

    func testNearDuplicateContentIsNotConfused() {
        // Mốc ở 300; khung mới ở 1260 (quá phần chồng nhau). Dời 440 trùng nội dung chu kỳ 260 trừ "số dòng":
        // không được ghép. Rồi cuộn về 700 thì ghép đúng.
        let page = Page.nearPeriodic(3000)
        let frames = [0, 300, 1260, 700].map { frame(page, at: $0) }
        let (s, steps) = run(frames)
        XCTAssertEqual(steps[1].dy, 300)
        XCTAssertEqual(steps[2], .noMatch)
        XCTAssertEqual(steps[3].dy, 400)
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter), expected(from: 0, through: 1500))
    }

    func testDarkTextSteadyScroll() {
        let page = Page.darkText(4000)
        var offset = 0
        var frames = [frame(page, at: 0, header: 30)]
        for dy in [17, 40, 133, 300, 51] {
            offset += dy
            frames.append(frame(page, at: offset, header: 30))
        }
        let (s, steps) = run(frames)
        XCTAssertEqual(steps.map(\.dy), [nil, 17, 40, 133, 300, 51])
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter), expected(from: 0, through: offset + 770, header: 30))
    }

    func testUnchanged() {
        let page = Page.random(2000)
        let (_, steps) = run([frame(page, at: 100), frame(page, at: 100), frame(page, at: 100, noise: 1, seed: 7)])
        XCTAssertEqual(steps, [.first, .unchanged, .unchanged])
    }

    func testScrollBackThenForward() {
        let page = Page.random(3000)
        let frames = [0, 200, 120, 40, 300].map { frame(page, at: $0, header: 30) }
        let (s, steps) = run(frames)
        XCTAssertEqual(steps[2], .scrolledBack)
        XCTAssertEqual(steps[3], .scrolledBack)
        XCTAssertEqual(steps[4].dy, 100)
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter),
                       expected(from: 0, through: 300 + 770, header: 30))
    }

    func testJumpPastOverlapIsNoMatchThenRecovers() {
        let page = Page.random(3000)
        let frames = [0, 100, 900, 600].map { frame(page, at: $0) }
        let (s, steps) = run(frames)
        XCTAssertEqual(steps[2], .noMatch)
        XCTAssertEqual(steps[3].dy, 500)
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter), expected(from: 0, through: 1400))
    }

    func testBlankPageNeverAppends() {
        let page = Page(rows: [[UInt8]](repeating: [UInt8](repeating: 255, count: 64), count: 3000))
        let (_, steps) = run([0, 100, 250].map { frame(page, at: $0) })
        XCTAssertFalse(steps.contains { $0.dy != nil })
    }

    func testRepeatingPatternIsNoMatch() {
        var rng = SplitMix(5)
        let period = (0..<20).map { _ in (0..<64).map { _ in UInt8.random(in: 0...255, using: &rng) } }
        let page = Page(rows: (0..<3000).map { period[$0 % 20] })
        let (_, steps) = run([frame(page, at: 0), frame(page, at: 30)])
        XCTAssertEqual(steps[1], .noMatch)
    }

    func testNoiseStillFindsOffset() {
        let page = Page.random(3000)
        let frames = [0, 120, 250, 333].map { frame(page, at: $0, header: 50, noise: 1, seed: 3) }
        let (s, steps) = run(frames)
        XCTAssertEqual(steps.map(\.dy), [nil, 120, 130, 83])
        XCTAssertEqual(rebuild(frames, steps, footer: s.stickyFooter),
                       expected(from: 0, through: 333 + 750, header: 50))
    }

    func testLimitReached() {
        var tuning = ScrollTuning()
        tuning.maxHeight = 1200
        let page = Page.random(3000)
        let (s, steps) = run([0, 300, 500].map { frame(page, at: $0) }, tuning: tuning)
        XCTAssertEqual(steps[2], .limitReached)
        XCTAssertEqual(s.totalHeight, 1100)
    }

    func testMismatchedFrameSizeIsNoMatch() {
        let page = Page.random(2000)
        let (_, steps) = run([frame(page, at: 0), frame(page, at: 100, height: 700)])
        XCTAssertEqual(steps[1], .noMatch)
    }
}

final class RowSignatureTests: XCTestCase {
    func testSampleColumnsSkipMargins() {
        // Lề trái 0,5 %, lề phải 4 % (thanh cuộn nổi).
        let cols = RowSignature.sampleColumns(width: 1000, samples: 64)
        XCTAssertEqual(cols.count, 64)
        XCTAssertEqual(cols.first, 5)
        XCTAssertEqual(cols.last, 959)
        XCTAssertEqual(cols, cols.sorted())
    }

    func testBGRALuma() {
        // Hai hàng, mỗi hàng 3 điểm BGRA, có đệm cuối hàng; lấy cột 0 và 2.
        let row1: [UInt8] = [255, 255, 255, 255, 0, 0, 255, 255, 0, 255, 0, 255, 9, 9, 9, 9]
        let row2: [UInt8] = [0, 0, 0, 255, 255, 0, 0, 255, 10, 20, 30, 255, 9, 9, 9, 9]
        var px = row1 + row2
        let sig = px.withUnsafeMutableBufferPointer {
            RowSignature(bgra: $0.baseAddress!, height: 2, bytesPerRow: 16, columns: [0, 2])
        }
        // Trắng → 255; xanh lá thuần → 150·255 >> 8 = 149; đen → 0; R30 G20 B10 → 5600 >> 8 = 21.
        XCTAssertEqual(sig.values, [255, 149, 0, 21])
    }

    func testRowDiff() {
        let a = RowSignature(rows: 2, samples: 2, values: [10, 20, 10, 30])
        XCTAssertEqual(a.rowDiff(0, a, 0), 0)
        XCTAssertEqual(a.rowDiff(0, a, 1), 5)
    }

    func testReducedAveragesColumnGroups() {
        let a = RowSignature(rows: 2, samples: 4, values: [0, 4, 8, 12, 1, 1, 3, 3])
        let r = a.reduced(toSamples: 2)
        XCTAssertEqual(r.rows, 2)
        XCTAssertEqual(r.samples, 2)
        XCTAssertEqual(r.values, [2, 10, 1, 3])
    }
}

final class ToolbarScrollModeTests: XCTestCase {
    func testScrollModeRoundTripAndOrder() {
        let suite = "ToolbarScrollModeTests"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        Preferences(defaults: defaults).lastToolbarMode = .scroll
        XCTAssertEqual(Preferences(defaults: defaults).lastToolbarMode, .scroll)
        XCTAssertEqual(ToolbarMode.allCases, [.region, .window, .screen, .scroll, .recordRegion, .recordScreen])
    }
}

private extension StitchStep {
    var dy: Int? { if case .appended(let dy, _) = self { dy } else { nil } }
}

/// Bộ sinh số giả ngẫu nhiên có hạt giống, để test lặp lại được.
private struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
