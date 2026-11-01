/// Tín hiệu của một khung để ghép ảnh cuộn: mỗi hàng điểm ảnh rút còn `samples` độ sáng xám (0–255)
/// lấy tại các cột chia đều. Mảng phẳng `rows × samples`, hàng trên cùng trước.
public struct RowSignature: Sendable {
    public let rows: Int
    public let samples: Int
    public let values: [UInt8]

    public init(rows: Int, samples: Int, values: [UInt8]) {
        precondition(values.count == rows * samples, "values phải có rows × samples phần tử")
        self.rows = rows
        self.samples = samples
        self.values = values
    }

    /// Các cột lấy mẫu, bỏ `margin` (tỉ lệ) ở mỗi mép để tránh thanh cuộn và viền cửa sổ.
    public static func sampleColumns(width: Int, samples: Int = 64, margin: Double = 0.04) -> [Int] {
        let edge = Int(Double(width) * margin)
        let span = max(width - 2 * edge - 1, 0)
        guard samples > 1 else { return [edge + span / 2] }
        return (0..<samples).map { edge + $0 * span / (samples - 1) }
    }

    /// Trung bình chênh lệch tuyệt đối giữa hàng `a` của tín hiệu này và hàng `b` của `other`.
    public func rowDiff(_ a: Int, _ other: RowSignature, _ b: Int) -> Double {
        values.withUnsafeBufferPointer { p in
            other.values.withUnsafeBufferPointer { q in
                Double(Self.rowSum(p.baseAddress! + a * samples, q.baseAddress! + b * samples, samples)) / Double(samples)
            }
        }
    }

    /// Gộp các mẫu liền nhau của mỗi hàng (trung bình) còn `count` mẫu, để tìm thô nhanh.
    public func reduced(toSamples count: Int) -> RowSignature {
        guard count < samples, count > 0 else { return self }
        let group = samples / count
        var out = [UInt8](repeating: 0, count: rows * count)
        values.withUnsafeBufferPointer { p in
            for r in 0..<rows {
                for g in 0..<count {
                    var sum = 0
                    for k in 0..<group { sum += Int(p[r * samples + g * group + k]) }
                    out[r * count + g] = UInt8(sum / group)
                }
            }
        }
        return RowSignature(rows: rows, samples: count, values: out)
    }

    @inline(__always)
    static func rowSum(_ a: UnsafePointer<UInt8>, _ b: UnsafePointer<UInt8>, _ n: Int) -> Int {
        var sum = 0
        for i in 0..<n { sum += abs(Int(a[i]) - Int(b[i])) }
        return sum
    }
}
