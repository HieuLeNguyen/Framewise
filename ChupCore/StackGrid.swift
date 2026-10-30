import CoreGraphics

/// Lưới khi xoè chồng thẻ: ô đều nhau, số cột tự tính để lưới gọn trong một phần màn hình.
public struct StackGrid: Equatable, Sendable {
    public static let cell = CGSize(width: 176, height: 124)
    public static let spacing: CGFloat = 8

    public let count: Int
    public let columns: Int
    public var rows: Int { max(1, (count + columns - 1) / columns) }

    /// Chọn ít cột nhất (tối đa `maxColumns` và vừa bề rộng `maxSize.width`) để lưới không cao quá `maxSize.height`;
    /// không đủ thì dùng số cột tối đa và cuộn.
    public init(count: Int, maxSize: CGSize, maxColumns: Int = 4) {
        self.count = max(0, count)
        let fit = Int((maxSize.width + Self.spacing) / (Self.cell.width + Self.spacing))
        let limit = max(1, min(maxColumns, fit, max(1, count)))
        var chosen = limit
        for c in 1...limit {
            let rows = (max(1, count) + c - 1) / c
            if Self.length(rows, Self.cell.height) <= maxSize.height { chosen = c; break }
        }
        columns = chosen
    }

    /// Kích thước toàn bộ lưới (có thể cao hơn khung hiển thị; khi đó cuộn).
    public var contentSize: CGSize {
        CGSize(width: Self.length(columns, Self.cell.width), height: Self.length(rows, Self.cell.height))
    }

    /// Ô của thẻ thứ `i` theo thứ tự mới → cũ: mới nhất ở góc gần mép màn hình của `position`.
    public func slot(_ i: Int, position: OverlayPosition) -> (row: Int, column: Int) {
        var row = i / columns, column = i % columns
        if position.expandsUpward { row = rows - 1 - row }
        if position.isTrailing { column = columns - 1 - column }
        return (row, column)
    }

    private static func length(_ n: Int, _ size: CGFloat) -> CGFloat {
        CGFloat(n) * size + CGFloat(max(n - 1, 0)) * spacing
    }
}
