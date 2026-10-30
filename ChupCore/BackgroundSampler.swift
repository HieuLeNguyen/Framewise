import CoreGraphics

/// Bản sao RGBA 8-bit sRGB của ảnh (gốc trên-trái) để đọc pixel nhiều lần không phải vẽ lại.
public struct BitmapSnapshot: Sendable {
    public let width: Int
    public let height: Int
    let bytes: [UInt8]

    public init(_ image: CGImage) {
        let width = image.width, height = image.height
        self.width = width
        self.height = height
        var buf = [UInt8](repeating: 0, count: width * height * 4)
        buf.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        bytes = buf
    }

    /// Hàng 0 của bộ nhớ CGContext là hàng trên cùng của ảnh.
    func pixel(_ x: Int, _ y: Int) -> (UInt8, UInt8, UInt8) {
        let i = (y * width + x) * 4
        return (bytes[i], bytes[i + 1], bytes[i + 2])
    }
}

public enum BackgroundSampler {
    /// Trung vị từng kênh của viền dày 2 px, cách khung 3 px ra ngoài (kẹp trong ảnh).
    /// Viền nằm hẳn ngoài ảnh thì lấy mép trong của khung.
    public static func color(around rect: CGRect, in snap: BitmapSnapshot) -> RGBA {
        let bounds = CGRect(x: 0, y: 0, width: snap.width, height: snap.height)
        var samples = ring(outer: rect.insetBy(dx: -5, dy: -5), inner: rect.insetBy(dx: -3, dy: -3), bounds: bounds, snap: snap)
        if samples.isEmpty {
            let inside = rect.intersection(bounds)
            samples = ring(outer: inside, inner: inside.insetBy(dx: 2, dy: 2), bounds: bounds, snap: snap)
        }
        guard !samples.isEmpty else { return .white }
        func median(_ k: KeyPath<(UInt8, UInt8, UInt8), UInt8>) -> Double {
            let v = samples.map { $0[keyPath: k] }.sorted()
            return Double(v[v.count / 2]) / 255
        }
        return RGBA(r: median(\.0), g: median(\.1), b: median(\.2), a: 1)
    }

    /// Vùng (kẹp trong ảnh) có đồng màu không: mọi mẫu lưới bước 2 px cách trung vị ≤ `tolerance` mỗi kênh.
    /// Vùng rỗng sau khi kẹp thì không.
    public static func isUniform(_ rect: CGRect, in snap: BitmapSnapshot, tolerance: UInt8 = 12) -> Bool {
        uniformColor(rect, in: snap, tolerance: tolerance) != nil
    }

    /// Màu trung vị của vùng nếu vùng đồng màu, không thì `nil`.
    public static func uniformColor(_ rect: CGRect, in snap: BitmapSnapshot, tolerance: UInt8 = 12) -> RGBA? {
        let r = rect.intersection(CGRect(x: 0, y: 0, width: snap.width, height: snap.height)).integral
        guard !r.isNull, r.width > 0, r.height > 0 else { return nil }
        var samples: [(UInt8, UInt8, UInt8)] = []
        for y in Swift.stride(from: Int(r.minY), to: min(Int(r.maxY), snap.height), by: 2) {
            for x in Swift.stride(from: Int(r.minX), to: min(Int(r.maxX), snap.width), by: 2) { samples.append(snap.pixel(x, y)) }
        }
        guard !samples.isEmpty else { return nil }
        func median(_ k: KeyPath<(UInt8, UInt8, UInt8), UInt8>) -> UInt8 {
            let v = samples.map { $0[keyPath: k] }.sorted()
            return v[v.count / 2]
        }
        let m = (median(\.0), median(\.1), median(\.2))
        func near(_ a: UInt8, _ b: UInt8) -> Bool { (a > b ? a - b : b - a) <= tolerance }
        guard samples.allSatisfy({ near($0.0, m.0) && near($0.1, m.1) && near($0.2, m.2) }) else { return nil }
        return RGBA(r: Double(m.0) / 255, g: Double(m.1) / 255, b: Double(m.2) / 255, a: 1)
    }

    private static func ring(outer: CGRect, inner: CGRect, bounds: CGRect, snap: BitmapSnapshot) -> [(UInt8, UInt8, UInt8)] {
        let o = outer.intersection(bounds).integral
        guard !o.isNull, o.width > 0, o.height > 0 else { return [] }
        let x0 = Int(o.minX), x1 = min(Int(o.maxX), snap.width), y0 = Int(o.minY), y1 = min(Int(o.maxY), snap.height)
        // Lấy thưa để khung lớn không chậm: tối đa ~2000 mẫu.
        let perimeter = 2 * (x1 - x0 + y1 - y0)
        let step = max(1, perimeter / 1000)
        let ix0 = max(x0, Int(inner.minX.rounded(.down))), ix1 = min(x1, Int(inner.maxX.rounded(.up)))
        var out: [(UInt8, UInt8, UInt8)] = []
        for y in y0..<y1 {
            let edgeRow = CGFloat(y) < inner.minY || CGFloat(y) >= inner.maxY
            if edgeRow {
                for x in Swift.stride(from: x0, to: x1, by: step) { out.append(snap.pixel(x, y)) }
            } else if (y - y0) % step == 0 {
                for x in x0..<max(x0, ix0) { out.append(snap.pixel(x, y)) }
                for x in min(x1, max(ix1, x0))..<x1 { out.append(snap.pixel(x, y)) }
            }
        }
        return out
    }
}
