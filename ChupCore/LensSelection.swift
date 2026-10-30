/// Các khối đang bôi đen trong khung dịch, theo chỉ số thứ tự đọc.
public struct LensSelection: Sendable {
    public private(set) var indices: Set<Int> = []
    private var anchor: Int?

    public init() {}

    /// Bắt đầu kéo từ khối `i`.
    public mutating func begin(_ i: Int) {
        anchor = i
        indices = [i]
    }

    /// Kéo tới khối `i`: chọn mọi khối giữa khối bắt đầu và `i`.
    public mutating func extend(to i: Int) {
        guard let anchor else { return }
        indices = Set(min(anchor, i)...max(anchor, i))
    }

    public mutating func select(_ i: Int) {
        anchor = i
        indices = [i]
    }

    public mutating func clear() {
        anchor = nil
        indices = []
    }
}
