/// Hoàn tác bằng ảnh chụp trạng thái. Mỗi thao tác hoàn tất là một `push`.
public struct UndoStack<State: Equatable & Sendable>: Sendable {
    public private(set) var current: State
    private var past: [State] = []
    private var future: [State] = []
    private let limit: Int

    /// `limit` = số trạng thái giữ lại, tính cả trạng thái hiện tại.
    public init(_ initial: State, limit: Int = 100) {
        current = initial
        self.limit = max(1, limit)
    }

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    public mutating func push(_ state: State) {
        guard state != current else { return }
        past.append(current)
        if past.count > limit - 1 { past.removeFirst(past.count - (limit - 1)) }
        current = state
        future.removeAll()
    }

    /// Thay trạng thái hiện tại mà không tạo bước mới (gộp một lần kéo thanh trượt thành một bước).
    public mutating func replaceCurrent(_ state: State) {
        current = state
        future.removeAll()
    }

    public mutating func undo() {
        guard let prev = past.popLast() else { return }
        future.append(current)
        current = prev
    }

    public mutating func redo() {
        guard let next = future.popLast() else { return }
        past.append(current)
        current = next
    }
}
