import CoreGraphics

/// Kích thước video: bộ mã H.264 cần hai chiều chẵn.
public enum RecordGeometry {
    /// Điểm × `scale`, làm tròn xuống số chẵn, tối thiểu 2.
    public static func outputSize(points: CGSize, scale: CGFloat) -> (width: Int, height: Int) {
        (Int(even(points.width * scale)), Int(even(points.height * scale)))
    }

    static func even(_ v: CGFloat) -> CGFloat { CGFloat(max(2, Int(v) / 2 * 2)) }
}
