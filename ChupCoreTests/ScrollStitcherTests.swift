import XCTest
@testable import ChupCore

/// Trang giả: mỗi hàng 64 mẫu. Mỗi khung mang theo "danh tính" từng hàng (hàng nào của trang, của header
/// hay footer) để ghép lại theo các bước trả về rồi so với trang gốc, không phụ thuộc nhiễu.
private struct Page {
    var rows: [[UInt8]]

    /// Hàng giả ngẫu nhiên, không lặp.
    static func random(_ count: Int, seed: UInt64 = 1) -> Page {
        var rng = SplitMix(seed)
        return Page(rows: (0..<count).map { _ in (0..<64).map { _ in UInt8.random(in: 0...255, using: &rng) } })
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
    let fixed = Page.random(header + footer, seed: 999)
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
    return Frame(sig: RowSignature(rows: height, samples: 64, values: values), ids: ids)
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
        let cols = RowSignature.sampleColumns(width: 1000, samples: 64)
        XCTAssertEqual(cols.count, 64)
        XCTAssertEqual(cols.first, 40)
        XCTAssertEqual(cols.last, 959)
        XCTAssertEqual(cols, cols.sorted())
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
