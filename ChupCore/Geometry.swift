import CoreGraphics

/// Các phép tính toạ độ thuần, không phụ thuộc AppKit.
public enum Geometry {
    /// Hình chữ nhật chuẩn hoá từ hai điểm kéo chuột (kéo theo chiều nào cũng được).
    public static func rect(from a: CGPoint, to b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// Đổi vùng chọn (điểm, gốc dưới-trái, trong khung của một màn hình) sang vùng pixel
    /// (gốc trên-trái) trên ảnh chụp màn hình đó. Trả `.null` nếu vùng nằm ngoài màn hình.
    public static func pixelRect(forSelection selection: CGRect, screenSizeInPoints size: CGSize, scale: CGFloat) -> CGRect {
        let clipped = selection.intersection(CGRect(origin: .zero, size: size))
        guard !clipped.isNull, !clipped.isEmpty else { return .null }
        return CGRect(x: clipped.minX * scale,
                      y: (size.height - clipped.maxY) * scale,
                      width: clipped.width * scale,
                      height: clipped.height * scale).integral
    }

    /// Đổi khung toàn cục kiểu CoreGraphics (gốc trên-trái màn hình chính, như `SCWindow.frame`)
    /// sang kiểu Cocoa (gốc dưới-trái màn hình chính, như `NSWindow.frame`).
    public static func cocoaRect(fromCG rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Vùng quá nhỏ (một chiều dưới ngưỡng) được coi là cú bấm chuột, không phải vùng chọn.
    public static func isClick(_ rect: CGRect, threshold: CGFloat = 4) -> Bool {
        rect.width < threshold || rect.height < threshold
    }
}
