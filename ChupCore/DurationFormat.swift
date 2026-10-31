import Foundation

/// Thời lượng dạng đồng hồ: `0:07`, `1:05`, `1:02:03` (làm tròn xuống theo giây).
public enum DurationFormat {
    public static func string(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.isFinite ? seconds : 0))
        let h = total / 3600, m = total / 60 % 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
