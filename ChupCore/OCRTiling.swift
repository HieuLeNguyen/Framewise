import CoreGraphics

/// Một đoạn ảnh để nhận dạng chữ: hàng `y..<y+height` (gốc trên-trái). Dòng chữ chỉ được giữ
/// khi điểm giữa theo chiều dọc nằm trong `keep`, để dòng ở phần chồng không bị lặp hay bị cắt đôi.
public struct OCRTile: Equatable, Sendable {
    public var y: Int
    public var height: Int
    public var keep: Range<Int>

    public init(y: Int, height: Int, keep: Range<Int>) {
        self.y = y
        self.height = height
        self.keep = keep
    }

    /// `rect` theo toạ độ ảnh gốc.
    public func keeps(_ rect: CGRect) -> Bool { keep.contains(Int(rect.midY.rounded(.down))) }
}

/// Vision thu nhỏ ảnh trước khi đọc: ảnh cao hơn khoảng 1,5 lần chiều rộng thì đọc sai nhiều,
/// cao gấp 3 trở lên thì gần như không đọc được (đo 2026-11-01: 1 600×2 400 đúng 40/40 dòng, 1 600×3 200 đúng 3/53),
/// nên chia ảnh thành các đoạn chồng mép rồi nhận dạng từng đoạn.
public enum OCRTiling {
    /// `overlap` nên lớn hơn hai lần chiều cao một dòng chữ lớn nhất.
    public static func tiles(width: Int, height: Int, maxRatio: Double = 1.25, overlap: Int = 200) -> [OCRTile] {
        let tile = max(Int(Double(width) * maxRatio), overlap * 4)
        guard height > tile else { return [OCRTile(y: 0, height: height, keep: 0..<height)] }
        let step = tile - overlap
        let count = (height - tile + step - 1) / step + 1
        let tops = (0..<count).map { min($0 * step, height - tile) }
        // Ranh giới giữa hai đoạn: giữa phần chồng.
        let bounds = [0] + zip(tops, tops.dropFirst()).map { ($1 + $0 + tile) / 2 } + [height]
        return tops.enumerated().map { i, y in OCRTile(y: y, height: tile, keep: bounds[i]..<bounds[i + 1]) }
    }
}
