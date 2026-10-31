import CoreGraphics

/// Một màn hình tham gia lượt chọn vùng.
/// `@unchecked Sendable`: mọi trường bất biến; CGImage an toàn khi chuyển luồng.
struct DisplayTarget: @unchecked Sendable {
    let displayID: CGDirectDisplayID
    let frame: CGRect           // khung Cocoa của NSScreen, theo điểm
    let scale: CGFloat          // backingScaleFactor
    let frozenImage: CGImage?   // chỉ có khi bật "Đóng băng màn hình"

    var pixelSize: CGSize { CGSize(width: frame.width * scale, height: frame.height * scale) }

    /// Khung pixel (gốc trên-trái màn hình) → khung điểm, toạ độ Cocoa toàn cục.
    func cocoaFrame(ofPixels r: CGRect) -> CGRect {
        CGRect(x: frame.minX + r.minX / scale, y: frame.maxY - r.maxY / scale, width: r.width / scale, height: r.height / scale)
    }

    /// Khung pixel → khung điểm, gốc trên-trái màn hình.
    func pointRect(ofPixels r: CGRect) -> CGRect {
        CGRect(x: r.minX / scale, y: r.minY / scale, width: r.width / scale, height: r.height / scale)
    }
}
