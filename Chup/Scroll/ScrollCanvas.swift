import CoreGraphics
import CoreVideo

/// Pixel của ảnh dài đang ghép. Mỗi phần là bản chép riêng (BGRA, không đệm cuối hàng), không giữ
/// tham chiếu tới bộ đệm của ScreenCaptureKit vì bộ đệm đó được dùng lại cho khung sau.
/// Chỉ dùng trên một hàng đợi (hàng đợi khung).
final class ScrollCanvas {
    private struct Strip {
        var data: Data
        var rows: Int
    }

    private(set) var width = 0
    private var first: Strip?
    private var strips: [Strip] = []
    private var footer: Strip?

    /// Ảnh xem trước thu nhỏ theo chiều rộng `previewWidth`, chỉ phần đáy cao tối đa `previewHeight`.
    let previewWidth: Int
    let previewHeight: Int
    private var previewStrips: [(image: CGImage, height: Int)] = []

    init(previewWidth: Int = 280, previewHeight: Int = 800) {
        self.previewWidth = previewWidth
        self.previewHeight = previewHeight
    }

    func setFirst(_ buffer: CVPixelBuffer) {
        width = CVPixelBufferGetWidth(buffer)
        let strip = Self.copy(buffer, rows: 0..<CVPixelBufferGetHeight(buffer))
        first = strip
        addPreview(strip)
    }

    /// Nối hàng `rows` của khung; `footer` là hàng chân của chính khung đó (thay chân cũ).
    func append(_ buffer: CVPixelBuffer, rows: Range<Int>, footer footerRows: Range<Int>) {
        let strip = Self.copy(buffer, rows: rows)
        strips.append(strip)
        footer = Self.copy(buffer, rows: footerRows)
        addPreview(strip)
    }

    /// Khung đầu `[0, rows − footer)`, các dải, rồi chân của khung nối gần nhất (chưa nối gì thì cả khung đầu).
    func compose(footer footerCount: Int) -> CGImage? {
        guard let first, width > 0 else { return nil }
        let rowBytes = width * 4
        let head = footer == nil ? first.rows : first.rows - footerCount
        let height = head + strips.reduce(0) { $0 + $1.rows } + (footer?.rows ?? 0)
        var out = Data(capacity: height * rowBytes)
        out.append(first.data.prefix(head * rowBytes))
        for strip in strips { out.append(strip.data) }
        if let footer { out.append(footer.data) }
        return Self.image(out, width: width, height: height)
    }

    /// Phần đáy của ảnh đang ghép (chưa kèm chân), thu nhỏ.
    func preview() -> CGImage? {
        var parts: [(image: CGImage, height: Int)] = []
        var height = 0
        for part in previewStrips.reversed() where height < previewHeight {
            parts.insert(part, at: 0)
            height += part.height
        }
        guard height > 0,
              let ctx = CGContext(data: nil, width: previewWidth, height: min(height, previewHeight), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        // Gốc dưới-trái: phần mới nhất nằm sát đáy.
        var y = 0
        for part in parts.reversed() {
            ctx.draw(part.image, in: CGRect(x: 0, y: y, width: previewWidth, height: part.height))
            y += part.height
        }
        return ctx.makeImage()
    }

    private func addPreview(_ strip: Strip) {
        guard let full = Self.image(strip.data, width: width, height: strip.rows) else { return }
        let height = max(1, Int((Double(strip.rows) * Double(previewWidth) / Double(width)).rounded()))
        guard let ctx = CGContext(data: nil, width: previewWidth, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return }
        ctx.interpolationQuality = .medium
        ctx.draw(full, in: CGRect(x: 0, y: 0, width: previewWidth, height: height))
        guard let small = ctx.makeImage() else { return }
        previewStrips.append((small, height))
        // Chỉ cần đủ phần đáy để xem trước.
        var kept = 0
        var keep = 0
        for part in previewStrips.reversed() {
            keep += 1
            kept += part.height
            if kept >= previewHeight { break }
        }
        previewStrips.removeFirst(previewStrips.count - keep)
    }

    private static func copy(_ buffer: CVPixelBuffer, rows: Range<Int>) -> Strip {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let rowBytes = CVPixelBufferGetWidth(buffer) * 4
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        var data = Data(count: rows.count * rowBytes)
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return Strip(data: data, rows: rows.count) }
        data.withUnsafeMutableBytes { out in
            for (i, y) in rows.enumerated() {
                memcpy(out.baseAddress! + i * rowBytes, base + y * stride, rowBytes)
            }
        }
        return Strip(data: data, rows: rows.count)
    }

    private static func image(_ data: Data, width: Int, height: Int) -> CGImage? {
        guard height > 0, let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
