import CoreGraphics
import Foundation

/// Góc xoay theo chiều kim đồng hồ.
public enum Rotation: Int, Codable, Sendable {
    case r0 = 0, r90 = 90, r180 = 180, r270 = 270

    public var clockwise: Rotation { Rotation(rawValue: (rawValue + 90) % 360)! }
    public var counterClockwise: Rotation { Rotation(rawValue: (rawValue + 270) % 360)! }
}

/// Toàn bộ chỉnh sửa của một ảnh: nét vẽ (toạ độ nguồn) và cắt/xoay/lật.
public struct AnnotationDocument: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version = currentVersion
    public var historyID: UUID
    public var canvasSize: CGSize          // kích thước pixel ảnh gốc
    public var crop: CGRect?               // toạ độ nguồn; nil = cả ảnh
    public var rotation: Rotation = .r0
    public var flipH = false
    public var flipV = false
    public var annotations: [Annotation] = []
    /// Nút gạt Gốc | Bản dịch: `false` thì ẩn mọi khối dịch (cả khi xuất ảnh).
    public var showTranslation = true

    public init(historyID: UUID, canvasSize: CGSize) {
        self.historyID = historyID
        self.canvasSize = canvasSize
    }

    public enum DecodeError: Error, Equatable { case unsupportedVersion(Int) }

    public var transform: DocumentTransform {
        DocumentTransform(canvasSize: canvasSize, crop: crop, rotation: rotation, flipH: flipH, flipV: flipV)
    }

    /// Ném `unsupportedVersion` khi file do phiên bản mới hơn tạo ra.
    public static func decode(_ data: Data) throws -> AnnotationDocument {
        struct Header: Decodable { let version: Int }
        let version = try JSONDecoder().decode(Header.self, from: data).version
        guard version <= currentVersion else { throw DecodeError.unsupportedVersion(version) }
        return try JSONDecoder().decode(AnnotationDocument.self, from: data)
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(self)
    }

    private enum CodingKeys: String, CodingKey {
        case version, historyID, canvasSize, crop, rotation, flipH, flipV, annotations, showTranslation
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        historyID = try c.decode(UUID.self, forKey: .historyID)
        let s = try c.decode([Double].self, forKey: .canvasSize)
        guard s.count == 2 else { throw DecodingError.dataCorruptedError(forKey: .canvasSize, in: c, debugDescription: "cần [w, h]") }
        canvasSize = CGSize(width: s[0], height: s[1])
        if let r = try c.decodeIfPresent([Double].self, forKey: .crop) {
            guard r.count == 4 else { throw DecodingError.dataCorruptedError(forKey: .crop, in: c, debugDescription: "cần [x, y, w, h]") }
            crop = CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
        }
        rotation = try c.decodeIfPresent(Rotation.self, forKey: .rotation) ?? .r0
        flipH = try c.decodeIfPresent(Bool.self, forKey: .flipH) ?? false
        flipV = try c.decodeIfPresent(Bool.self, forKey: .flipV) ?? false
        annotations = try c.decodeIfPresent([Annotation].self, forKey: .annotations) ?? []
        showTranslation = try c.decodeIfPresent(Bool.self, forKey: .showTranslation) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(historyID, forKey: .historyID)
        try c.encode([Double(canvasSize.width), Double(canvasSize.height)], forKey: .canvasSize)
        if let crop {
            try c.encode([Double(crop.minX), Double(crop.minY), Double(crop.width), Double(crop.height)], forKey: .crop)
        } else {
            try c.encodeNil(forKey: .crop)
        }
        try c.encode(rotation, forKey: .rotation)
        try c.encode(flipH, forKey: .flipH)
        try c.encode(flipV, forKey: .flipV)
        try c.encode(annotations, forKey: .annotations)
        try c.encode(showTranslation, forKey: .showTranslation)
    }
}
