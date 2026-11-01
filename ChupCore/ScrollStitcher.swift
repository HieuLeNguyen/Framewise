/// Ngưỡng của thuật toán ghép cuộn. Chi phí là trung bình chênh lệch độ sáng (0–255) giữa các hàng.
public struct ScrollTuning: Sendable {
    /// Hai hàng chênh không quá ngần này thì coi như giống nhau.
    public var sameRow = 2.0
    /// Chi phí tối đa để chấp nhận một độ dời.
    public var maxCost = 6.0
    /// Ứng viên tốt thứ hai phải tệ hơn ít nhất ngần này lần, và hơn ít nhất `minMargin`; không thì là mơ hồ.
    public var ambiguity = 1.5
    public var minMargin = 2.0
    /// Ứng viên thứ hai phải cách ứng viên tốt nhất hơn ngần này hàng.
    public var separation = 4
    public var minOverlapRows = 24
    public var minOverlapFraction = 0.15
    public var maxStickyFraction = 0.4
    public var minBandRows = 48
    /// Tìm thô với mọi độ dời trên tín hiệu gộp cột còn `coarseSamples` mẫu, so cách `coarseRowStride` hàng;
    /// rồi tinh chỉnh `seeds` ứng viên tốt nhất ±`refine` hàng ở đủ mẫu, so cách `refineRowStride` hàng.
    public var coarseSamples = 8
    public var coarseRowStride = 4
    public var refineRowStride = 2
    public var refine = 2
    public var seeds = 6
    /// Xác minh: trong phần chồng nhau, ít nhất `verifyFraction` số hàng có nét (tương phản ≥ `textured`)
    /// phải trùng khít — trung bình ≤ `sameRow` và không điểm nào lệch quá `maxPixelDiff`. Ảnh màn hình cuộn thật
    /// chép y nguyên từng điểm; nội dung chỉ "na ná" (log, code lặp, khác mỗi số dòng) thì không qua.
    public var verifyFraction = 0.9
    public var maxPixelDiff = 48
    public var textured = 16
    public var minTexturedRows = 4
    public var maxHeight = 30_000

    public init() {}
}

public enum StitchStep: Equatable, Sendable {
    /// Khung đầu, thành mốc.
    case first
    /// Nội dung không cuộn (có thể đổi tại chỗ).
    case unchanged
    /// Cuộn lên so với mốc: bỏ qua, giữ mốc.
    case scrolledBack
    /// Không tìm được độ dời chắc chắn (cuộn quá nhanh, trang trắng, hoa văn lặp): bỏ qua, giữ mốc.
    case noMatch
    /// Nối thêm thì vượt `maxHeight`.
    case limitReached
    /// Nội dung cuộn lên `dy` hàng; `rows` là các hàng của khung mới cần nối vào đáy ảnh.
    case appended(dy: Int, rows: Range<Int>)
}

/// Ghép các khung của một vùng đang được người dùng cuộn xuống thành một ảnh dài.
/// Không giữ pixel: chỉ so tín hiệu hàng và trả về hàng nào cần chép. Ảnh cuối gồm hàng `[0, rows − F)`
/// của khung đầu, rồi các dải `appended`, rồi hàng `[rows − F, rows)` của khung được nối gần nhất.
public final class ScrollStitcher {
    public let tuning: ScrollTuning
    /// Số hàng header/footer đứng yên; khoá ở lần nối đầu tiên.
    public private(set) var stickyHeader = 0
    public private(set) var stickyFooter = 0
    /// Chiều cao ảnh nếu kết thúc lúc này.
    public private(set) var totalHeight = 0

    /// Mô tả ngắn lần `add` gần nhất không khớp (để ghi log chẩn đoán).
    public private(set) var diagnostics = ""

    private var anchor: RowSignature?
    private var anchorCoarse: RowSignature?
    private var locked = false

    public init(tuning: ScrollTuning = .init()) {
        self.tuning = tuning
    }

    public func add(_ sig: RowSignature) -> StitchStep {
        guard let anchor, let anchorCoarse else {
            anchor = sig
            anchorCoarse = sig.reduced(toSamples: tuning.coarseSamples)
            totalHeight = sig.rows
            return .first
        }
        guard sig.rows == anchor.rows, sig.samples == anchor.samples else { return .noMatch }
        let n = sig.rows
        if (0..<n).allSatisfy({ anchor.rowDiff($0, sig, $0) <= tuning.sameRow }) { return .unchanged }

        let (h, f) = locked ? (stickyHeader, stickyFooter) : sticky(anchor, sig)
        let band = n - h - f
        guard band >= tuning.minBandRows else { return .noMatch }
        let minOverlap = max(tuning.minOverlapRows, Int((Double(band) * tuning.minOverlapFraction).rounded(.up)))
        let maxDy = band - minOverlap
        guard maxDy >= 1 else { return .noMatch }

        // Tìm thô: mọi độ dời nguyên, trên tín hiệu ít cột. Giữ vài ứng viên tốt nhất, không sát nhau.
        let coarse = sig.reduced(toSamples: tuning.coarseSamples)
        let candidates = (-maxDy...maxDy).map {
            (dy: $0, cost: Self.cost(anchorCoarse, coarse, $0, h, n - f, stride: tuning.coarseRowStride))
        }
        var seeds: [Int] = []
        for candidate in candidates.sorted(by: { $0.cost < $1.cost }) where seeds.count < tuning.seeds {
            if !seeds.contains(where: { abs($0 - candidate.dy) <= tuning.refine }) { seeds.append(candidate.dy) }
        }
        let full = { (dy: Int) in Self.cost(anchor, sig, dy, h, n - f, stride: self.tuning.refineRowStride) }
        if full(0) <= tuning.sameRow { return .unchanged }
        let refined = seeds.map { seed in
            (max(-maxDy, seed - tuning.refine)...min(maxDy, seed + tuning.refine))
                .map { (dy: $0, cost: full($0)) }.min { $0.cost < $1.cost }!
        }
        guard let best = refined.min(by: { $0.cost < $1.cost }) else { return .noMatch }
        if best.dy == 0 { return .unchanged }

        // Chỉ tin các ứng viên trùng khít; còn nhiều ứng viên trùng khít ở xa nhau (hoa văn lặp) là mơ hồ.
        // Xác minh theo thứ tự chi phí tăng dần; đủ hai ứng viên là biết có mơ hồ hay không.
        var verified: [(dy: Int, cost: Double)] = []
        for candidate in refined.sorted(by: { $0.cost < $1.cost }) where candidate.cost <= tuning.maxCost && verified.count < 2 {
            if verify(anchor, sig, candidate.dy, h, n - f) { verified.append(candidate) }
        }
        guard let (dy, cost) = verified.min(by: { $0.cost < $1.cost }) else {
            let (textured, same) = match(anchor, sig, best.dy, h, n - f)
            diagnostics = "dy \(best.dy) chi phí \(String(format: "%.1f", best.cost)) trùng \(same)/\(textured) dải \(h)..<\(n - f)"
            return .noMatch
        }
        if dy == 0 { return .unchanged }
        if let other = verified.filter({ abs($0.dy - dy) > tuning.separation }).map(\.cost).min() {
            guard other >= cost * tuning.ambiguity, other - cost >= tuning.minMargin else { return .noMatch }
        }

        if dy < 0 { return .scrolledBack }
        guard totalHeight + dy <= tuning.maxHeight else { return .limitReached }
        if !locked {
            stickyHeader = h
            stickyFooter = f
            locked = true
        }
        self.anchor = sig
        self.anchorCoarse = coarse
        totalHeight += dy
        return .appended(dy: dy, rows: (n - f - dy)..<(n - f))
    }

    /// Số hàng đầu và cuối giống mốc ở cùng vị trí, mỗi phần tối đa `maxStickyFraction`.
    private func sticky(_ a: RowSignature, _ b: RowSignature) -> (Int, Int) {
        let limit = Int(Double(a.rows) * tuning.maxStickyFraction)
        var h = 0
        while h < limit, a.rowDiff(h, b, h) <= tuning.sameRow { h += 1 }
        var f = 0
        while f < limit, a.rowDiff(a.rows - 1 - f, b, a.rows - 1 - f) <= tuning.sameRow { f += 1 }
        return (h, f)
    }

    private func verify(_ anchor: RowSignature, _ sig: RowSignature, _ dy: Int, _ lo: Int, _ hi: Int) -> Bool {
        let (textured, same) = match(anchor, sig, dy, lo, hi)
        return textured >= tuning.minTexturedRows && Double(same) >= tuning.verifyFraction * Double(textured)
    }

    /// Số hàng có nét trong phần chồng nhau, và số hàng trong đó trùng khít.
    private func match(_ anchor: RowSignature, _ sig: RowSignature, _ dy: Int, _ lo: Int, _ hi: Int) -> (Int, Int) {
        let start = max(lo, lo - dy), end = min(hi, hi - dy)
        guard end > start else { return (0, 0) }
        let n = sig.samples
        var textured = 0, same = 0
        anchor.values.withUnsafeBufferPointer { p in
            sig.values.withUnsafeBufferPointer { q in
                for y in start..<end {
                    let a = p.baseAddress! + (y + dy) * n, b = q.baseAddress! + y * n
                    guard RowSignature.rowRange(a, n) >= tuning.textured else { continue }
                    textured += 1
                    if Double(RowSignature.rowSum(a, b, n)) <= tuning.sameRow * Double(n),
                       RowSignature.rowMax(a, b, n) <= tuning.maxPixelDiff { same += 1 }
                }
            }
        }
        return (textured, same)
    }

    /// Chi phí khi nội dung đã cuộn lên `dy` hàng: hàng `y` của khung mới so với hàng `y + dy` của mốc,
    /// chỉ trong dải `[lo, hi)`. Không có hàng chồng nhau thì vô cùng.
    static func cost(_ anchor: RowSignature, _ sig: RowSignature, _ dy: Int, _ lo: Int, _ hi: Int, stride step: Int = 1) -> Double {
        let start = max(lo, lo - dy), end = min(hi, hi - dy)
        guard end > start else { return .infinity }
        let n = sig.samples
        var count = 0
        let total = anchor.values.withUnsafeBufferPointer { p in
            sig.values.withUnsafeBufferPointer { q in
                var sum = 0
                for y in Swift.stride(from: start, to: end, by: step) {
                    sum += RowSignature.rowSum(p.baseAddress! + (y + dy) * n, q.baseAddress! + y * n, n)
                    count += 1
                }
                return sum
            }
        }
        return Double(total) / Double(count * n)
    }
}
