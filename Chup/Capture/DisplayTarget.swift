import CoreGraphics

/// Một màn hình tham gia lượt chọn vùng.
/// `@unchecked Sendable`: mọi trường bất biến; CGImage an toàn khi chuyển luồng.
struct DisplayTarget: @unchecked Sendable {
    let displayID: CGDirectDisplayID
    let frame: CGRect           // khung Cocoa của NSScreen, theo điểm
    let scale: CGFloat          // backingScaleFactor
    let frozenImage: CGImage?   // chỉ có khi bật "Đóng băng màn hình"

    var pixelSize: CGSize { CGSize(width: frame.width * scale, height: frame.height * scale) }
}
