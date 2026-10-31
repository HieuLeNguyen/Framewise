import CoreGraphics

/// Các mốc thời gian và kích thước khi đổi một đoạn video sang GIF.
public struct GIFPlan: Equatable, Sendable {
    /// Mốc lấy khung (giây, tính từ đầu clip).
    public var times: [Double]
    /// Kích thước pixel của GIF, luôn chẵn.
    public var size: CGSize
    /// Thời gian hiện mỗi khung (giây).
    public var delay: Double

    /// `range` ngoài clip thì bị kẹp lại; clip quá ngắn vẫn có một khung.
    public init(duration: Double, range: ClosedRange<Double>?, source: CGSize, fps: Int = 12, maxWidth: CGFloat = 800) {
        let lower = max(0, range?.lowerBound ?? 0)
        let upper = min(duration, range?.upperBound ?? duration)
        let step = 1 / Double(fps)
        let count = max(1, Int(((upper - lower) * Double(fps)).rounded()))
        delay = step
        times = (0..<count).map { lower + Double($0) * step }
        let factor = min(1, maxWidth / max(source.width, 1))
        size = CGSize(width: RecordGeometry.even(source.width * factor),
                      height: RecordGeometry.even(source.height * factor))
    }
}
