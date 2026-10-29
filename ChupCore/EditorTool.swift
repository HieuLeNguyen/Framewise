/// Các công cụ của trình chỉnh sửa và phím tắt một chữ.
public enum EditorTool: String, CaseIterable, Sendable {
    case select, arrow, rect, ellipse, line, pen, highlight, text, counter, redact, crop

    public var shortcut: Character {
        switch self {
        case .select: "V"
        case .arrow: "A"
        case .rect: "R"
        case .ellipse: "O"
        case .line: "L"
        case .pen: "P"
        case .highlight: "H"
        case .text: "T"
        case .counter: "N"
        case .redact: "B"
        case .crop: "C"
        }
    }

    public init?(shortcut: Character) {
        guard let tool = Self.allCases.first(where: { $0.shortcut == Character(shortcut.uppercased()) }) else { return nil }
        self = tool
    }

    /// Kiểu nét khi người dùng chưa chỉnh lần nào.
    public var defaultStyle: AnnotationStyle {
        var s = AnnotationStyle()
        switch self {
        case .highlight: s.color = .yellow; s.width = 20; s.shadow = false
        case .pen: s.width = 4
        case .text: s.fontSize = 36; s.textBackground = .solid
        case .counter: s.fontSize = 28
        case .redact: s.color = .black; s.shadow = false
        default: break
        }
        return s
    }
}
