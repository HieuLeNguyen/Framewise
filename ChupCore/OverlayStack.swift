/// Các thẻ ảnh vừa chụp, cũ → mới, giới hạn số lượng.
public struct OverlayStack<Item: Identifiable> {
    public private(set) var items: [Item] = []
    public let limit: Int

    public init(limit: Int = 20) { self.limit = max(1, limit) }

    public var top: Item? { items.last }
    public var count: Int { items.count }
    public var isEmpty: Bool { items.isEmpty }

    /// Thêm lên trên cùng; vượt giới hạn thì bỏ thẻ cũ nhất.
    public mutating func push(_ item: Item) {
        items.append(item)
        if items.count > limit { items.removeFirst(items.count - limit) }
    }

    public mutating func remove(id: Item.ID) { items.removeAll { $0.id == id } }
    public mutating func removeAll() { items.removeAll() }
}
