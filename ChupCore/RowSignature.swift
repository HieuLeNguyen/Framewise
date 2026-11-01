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

    /// Tín hiệu từ ảnh BGRA 8 bit: độ sáng xám `(77R + 150G + 29B) >> 8` tại `columns` của mỗi hàng.
    public init(bgra base: UnsafePointer<UInt8>, height: Int, bytesPerRow: Int, columns: [Int]) {
        let samples = columns.count
        var values = [UInt8](repeating: 0, count: height * samples)
        columns.withUnsafeBufferPointer { cols in
            values.withUnsafeMutableBufferPointer { out in
                for y in 0..<height {
                    let row = base + y * bytesPerRow
                    for i in 0..<samples {
                        let px = row + cols[i] * 4
                        out[y * samples + i] = UInt8((77 * Int(px[2]) + 150 * Int(px[1]) + 29 * Int(px[0])) >> 8)
                    }
                }
            }
        }
        self.init(rows: height, samples: samples, values: values)
    }

    /// Các cột lấy mẫu chia đều, bỏ một ít mép trái (viền) và nhiều hơn ở mép phải (thanh cuộn nổi hiện khi cuộn).
    /// Mép trái giữ hẹp vì số dòng, rãnh code… thường nằm ở đó và là thứ phân biệt các đoạn na ná nhau.
    public static func sampleColumns(width: Int, samples: Int = 64, leading: Double = 0.005, trailing: Double = 0.04) -> [Int] {
        let left = Int(Double(width) * leading), right = Int(Double(width) * trailing)
        let span = max(width - left - right - 1, 0)
        guard samples > 1 else { return [left + span / 2] }
        return (0..<samples).map { left + $0 * span / (samples - 1) }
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

    /// Chênh lệch lớn nhất giữa hai hàng.
    @inline(__always)
    static func rowMax(_ a: UnsafePointer<UInt8>, _ b: UnsafePointer<UInt8>, _ n: Int) -> Int {
        var m = 0
        for i in 0..<n { m = max(m, abs(Int(a[i]) - Int(b[i]))) }
        return m
    }

    /// Độ tương phản trong một hàng (sáng nhất − tối nhất); hàng trơn thì gần 0.
    @inline(__always)
    static func rowRange(_ a: UnsafePointer<UInt8>, _ n: Int) -> Int {
        var lo = 255, hi = 0
        for i in 0..<n { lo = min(lo, Int(a[i])); hi = max(hi, Int(a[i])) }
        return hi - lo
    }

    @inline(__always)
    static func rowSum(_ a: UnsafePointer<UInt8>, _ b: UnsafePointer<UInt8>, _ n: Int) -> Int {
        var sum = 0
        for i in 0..<n { sum += abs(Int(a[i]) - Int(b[i])) }
        return sum
    }
}
