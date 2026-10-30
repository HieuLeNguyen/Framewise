import CoreGraphics

/// Phát hiện nội dung một vùng màn hình đã đổi và đã đứng yên, để khung ghim chỉ dịch lại khi cần.
/// So ảnh thu về 32×32 thang xám; chênh trung bình vượt `threshold` (0…1) là đã đổi.
public struct ChangeDetector: Sendable {
    public enum Change: Sendable { case same, changed, settled }

    static let side = 32
    private let threshold: Double
    private var last: [UInt8]?
    private var lastSize: (Int, Int)?
    private var pending = false

    public init(threshold: Double = 0.02) { self.threshold = threshold }

    /// Ảnh đầu tiên chỉ làm mốc (`same`). Sau một chuỗi `changed`, lần đầu giống lần trước là `settled`.
    public mutating func feed(_ snap: BitmapSnapshot) -> Change {
        let thumb = Self.thumbnail(snap)
        defer { last = thumb; lastSize = (snap.width, snap.height) }
        guard let last, let lastSize else { return .same }
        let resized = lastSize != (snap.width, snap.height)
        if resized || Self.difference(last, thumb) > threshold {
            pending = true
            return .changed
        }
        if pending {
            pending = false
            return .settled
        }
        return .same
    }

    /// Trung bình độ sáng của từng ô trong lưới 32×32.
    static func thumbnail(_ snap: BitmapSnapshot) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: side * side)
        guard snap.width > 0, snap.height > 0 else { return out }
        for cy in 0..<side {
            let y0 = cy * snap.height / side, y1 = max(y0 + 1, (cy + 1) * snap.height / side)
            for cx in 0..<side {
                let x0 = cx * snap.width / side, x1 = max(x0 + 1, (cx + 1) * snap.width / side)
                var sum = 0, n = 0
                // Lấy thưa trong ô lớn để giữ nhanh.
                let sy = max(1, (y1 - y0) / 8), sx = max(1, (x1 - x0) / 8)
                for y in Swift.stride(from: y0, to: min(y1, snap.height), by: sy) {
                    for x in Swift.stride(from: x0, to: min(x1, snap.width), by: sx) {
                        let p = snap.pixel(x, y)
                        sum += (Int(p.0) * 299 + Int(p.1) * 587 + Int(p.2) * 114) / 1000
                        n += 1
                    }
                }
                out[cy * side + cx] = UInt8(n > 0 ? sum / n : 0)
            }
        }
        return out
    }

    static func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 1 }
        let total = zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return Double(total) / Double(a.count) / 255
    }
}
