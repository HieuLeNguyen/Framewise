import CoreGraphics
import Foundation

/// Màu RGBA 0…1, mã hoá JSON thành mảng [r, g, b, a].
public struct RGBA: Codable, Hashable, Sendable {
    public var r, g, b, a: Double

    public init(r: Double, g: Double, b: Double, a: Double) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    public static let red = RGBA(r: 1, g: 0.23, b: 0.19, a: 1)
    public static let yellow = RGBA(r: 1, g: 0.8, b: 0, a: 1)
    public static let green = RGBA(r: 0.2, g: 0.78, b: 0.35, a: 1)
    public static let blue = RGBA(r: 0, g: 0.48, b: 1, a: 1)
    public static let white = RGBA(r: 1, g: 1, b: 1, a: 1)
    public static let black = RGBA(r: 0, g: 0, b: 0, a: 1)

    public var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }

    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        r = try c.decode(Double.self); g = try c.decode(Double.self)
        b = try c.decode(Double.self); a = try c.decode(Double.self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(r); try c.encode(g); try c.encode(b); try c.encode(a)
    }
}

public enum TextBackground: String, Codable, Sendable { case none, solid, outline }
public enum RedactMode: String, Codable, Sendable { case pixelate, blur, solid }

public struct AnnotationStyle: Codable, Hashable, Sendable {
    public var color: RGBA = .red
    public var width: Double = 6
    public var shadow = true
    public var filled = false
    public var cornerRadius: Double = 0
    public var fontSize: Double = 28
    public var textBackground: TextBackground = .none
    public var redactMode: RedactMode = .pixelate

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case color, width, shadow, filled, cornerRadius, fontSize, textBackground, redactMode
    }

    /// Khoá thiếu thì dùng giá trị mặc định, để file cũ/mới đều đọc được.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AnnotationStyle()
        color = try c.decodeIfPresent(RGBA.self, forKey: .color) ?? d.color
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? d.width
        shadow = try c.decodeIfPresent(Bool.self, forKey: .shadow) ?? d.shadow
        filled = try c.decodeIfPresent(Bool.self, forKey: .filled) ?? d.filled
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? d.cornerRadius
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? d.fontSize
        textBackground = try c.decodeIfPresent(TextBackground.self, forKey: .textBackground) ?? d.textBackground
        redactMode = try c.decodeIfPresent(RedactMode.self, forKey: .redactMode) ?? d.redactMode
    }
}

/// Một đoạn chữ đã dịch đè lên ảnh. `rect` theo pixel ảnh gốc, gốc trên-trái.
public struct TranslationBlock: Hashable, Sendable {
    public var rect: CGRect
    public var original: String
    public var translated: String
    public var background: RGBA
    public var foreground: RGBA
    /// Chiều cao dòng chữ gốc (pixel), giới hạn cỡ chữ dịch để không to hơn bản gốc.
    public var lineHeight: Double

    /// `foreground` mặc định đen hoặc trắng, tương phản với nền; `lineHeight` mặc định bằng chiều cao khung.
    public init(rect: CGRect, original: String, translated: String, background: RGBA, foreground: RGBA? = nil,
                lineHeight: Double? = nil) {
        self.rect = rect
        self.original = original
        self.translated = translated
        self.background = background
        self.foreground = foreground ?? (background.luminance > 0.6 ? .black : .white)
        self.lineHeight = lineHeight ?? Double(rect.height)
    }
}

extension RGBA {
    /// Độ sáng tương đối (hệ số Rec. 709).
    public var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
}

/// Một nét vẽ. Toạ độ theo pixel của ảnh gốc, gốc trên-trái.
public struct Annotation: Hashable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable {
        case arrow(from: CGPoint, to: CGPoint)
        case line(from: CGPoint, to: CGPoint)
        case rect(CGRect)
        case ellipse(CGRect)
        case pen([CGPoint])
        case highlight([CGPoint])
        case text(origin: CGPoint, string: String)      // origin = góc trên-trái ô chữ
        case counter(center: CGPoint, number: Int)
        case redact(CGRect)
        case translation(TranslationBlock)
        case unknown(JSONValue)                          // loại từ phiên bản sau: giữ nguyên dạng thô
    }

    public var id: UUID
    public var kind: Kind
    public var style: AnnotationStyle

    public init(id: UUID = UUID(), kind: Kind, style: AnnotationStyle) {
        self.id = id
        self.kind = kind
        self.style = style
    }
}

// MARK: - JSON: object phẳng { "type", "id", …, "style" }; điểm = [x, y], khung = [x, y, w, h]

extension Annotation: Codable {
    private enum Key: String, CodingKey {
        case type, id, style, from, to, rect, points, origin, string, center, number
        case original, translated, background, foreground, lineHeight
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let type = try c.decode(String.self, forKey: .type)
        id = try c.decode(UUID.self, forKey: .id)
        func point(_ k: Key) throws -> CGPoint { try Self.point(c.decode([Double].self, forKey: k)) }
        func rect() throws -> CGRect { try Self.rect(c.decode([Double].self, forKey: .rect)) }
        func points() throws -> [CGPoint] { try c.decode([[Double]].self, forKey: .points).map(Self.point) }

        switch type {
        case "arrow": kind = .arrow(from: try point(.from), to: try point(.to))
        case "line": kind = .line(from: try point(.from), to: try point(.to))
        case "rect": kind = .rect(try rect())
        case "ellipse": kind = .ellipse(try rect())
        case "pen": kind = .pen(try points())
        case "highlight": kind = .highlight(try points())
        case "text": kind = .text(origin: try point(.origin), string: try c.decode(String.self, forKey: .string))
        case "counter": kind = .counter(center: try point(.center), number: try c.decode(Int.self, forKey: .number))
        case "redact": kind = .redact(try rect())
        case "translation":
            kind = .translation(TranslationBlock(
                rect: try rect(), original: try c.decode(String.self, forKey: .original),
                translated: try c.decode(String.self, forKey: .translated),
                background: try c.decode(RGBA.self, forKey: .background),
                foreground: try c.decodeIfPresent(RGBA.self, forKey: .foreground),
                lineHeight: try c.decodeIfPresent(Double.self, forKey: .lineHeight)))
        default:
            style = AnnotationStyle()
            kind = .unknown(try JSONValue(from: decoder))
            return
        }
        style = try c.decodeIfPresent(AnnotationStyle.self, forKey: .style) ?? AnnotationStyle()
    }

    public func encode(to encoder: Encoder) throws {
        if case .unknown(let raw) = kind {
            try raw.encode(to: encoder)
            return
        }
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: .id)
        try c.encode(style, forKey: .style)
        func put(_ p: CGPoint, _ k: Key) throws { try c.encode([Double(p.x), Double(p.y)], forKey: k) }
        func put(_ r: CGRect) throws {
            try c.encode([Double(r.minX), Double(r.minY), Double(r.width), Double(r.height)], forKey: .rect)
        }
        func put(_ ps: [CGPoint]) throws { try c.encode(ps.map { [Double($0.x), Double($0.y)] }, forKey: .points) }

        switch kind {
        case let .arrow(from, to): try c.encode("arrow", forKey: .type); try put(from, .from); try put(to, .to)
        case let .line(from, to): try c.encode("line", forKey: .type); try put(from, .from); try put(to, .to)
        case let .rect(r): try c.encode("rect", forKey: .type); try put(r)
        case let .ellipse(r): try c.encode("ellipse", forKey: .type); try put(r)
        case let .pen(ps): try c.encode("pen", forKey: .type); try put(ps)
        case let .highlight(ps): try c.encode("highlight", forKey: .type); try put(ps)
        case let .text(origin, string):
            try c.encode("text", forKey: .type); try put(origin, .origin); try c.encode(string, forKey: .string)
        case let .counter(center, number):
            try c.encode("counter", forKey: .type); try put(center, .center); try c.encode(number, forKey: .number)
        case let .redact(r): try c.encode("redact", forKey: .type); try put(r)
        case let .translation(b):
            try c.encode("translation", forKey: .type); try put(b.rect)
            try c.encode(b.original, forKey: .original); try c.encode(b.translated, forKey: .translated)
            try c.encode(b.background, forKey: .background); try c.encode(b.foreground, forKey: .foreground)
            try c.encode(b.lineHeight, forKey: .lineHeight)
        case .unknown: break
        }
    }

    private static func point(_ v: [Double]) throws -> CGPoint {
        guard v.count == 2 else { throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "điểm cần 2 số")) }
        return CGPoint(x: v[0], y: v[1])
    }

    private static func rect(_ v: [Double]) throws -> CGRect {
        guard v.count == 4 else { throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "khung cần 4 số")) }
        return CGRect(x: v[0], y: v[1], width: v[2], height: v[3])
    }
}
