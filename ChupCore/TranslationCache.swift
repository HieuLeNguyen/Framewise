/// Bộ đệm bản dịch theo (ngôn ngữ nguồn, đích, chữ), bỏ mục lâu không dùng nhất khi đầy.
public struct TranslationCache: Sendable {
    private struct Key: Hashable, Sendable {
        let source: String?
        let target: String
        let text: String
    }

    private let limit: Int
    private var values: [Key: String] = [:]
    private var order: [Key] = []          // cũ → mới dùng

    public init(limit: Int = 200) { self.limit = max(1, limit) }

    public var count: Int { values.count }

    public subscript(source source: String?, target target: String, text text: String) -> String? {
        mutating get {
            let key = Key(source: source, target: target, text: text)
            guard let value = values[key] else { return nil }
            touch(key)
            return value
        }
        set {
            let key = Key(source: source, target: target, text: text)
            guard let newValue else {
                values[key] = nil
                order.removeAll { $0 == key }
                return
            }
            values[key] = newValue
            touch(key)
            while order.count > limit { values[order.removeFirst()] = nil }
        }
    }

    private mutating func touch(_ key: Key) {
        order.removeAll { $0 == key }
        order.append(key)
    }
}
