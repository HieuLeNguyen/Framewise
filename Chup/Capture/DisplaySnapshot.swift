import CoreGraphics

/// Ảnh "đóng băng" của một màn hình tại thời điểm bấm phím.
struct DisplaySnapshot {
    let displayID: CGDirectDisplayID
    let image: CGImage          // pixel thật
    let frame: CGRect           // khung Cocoa của NSScreen, theo điểm
    let scale: CGFloat          // backingScaleFactor
}
