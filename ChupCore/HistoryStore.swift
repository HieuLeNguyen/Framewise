import CoreGraphics
import Foundation
import ImageIO

public struct HistoryItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var exportedPath: String?
    /// Lần lưu gần nhất từ trình chỉnh sửa; chỉ mục cũ không có trường này.
    public var editedAt: Date? = nil
}

/// Kết quả đọc nét vẽ đã lưu của một mục lịch sử.
public enum DocumentLoad: Equatable, Sendable {
    case none
    case loaded(AnnotationDocument)
    case corrupt
    case unsupported(Int)
}

/// Lịch sử ảnh chụp trong container của app: `<id>.png`, `<id>-thumb.png` và `index.json`.
/// Chỉ mục hỏng được cách ly (đổi tên) rồi dựng lại từ các file ảnh còn lại.
public actor HistoryStore {
    public private(set) var items: [HistoryItem] = []   // mới nhất trước

    private let directory: URL
    private let now: @Sendable () -> Date
    private var indexURL: URL { directory.appendingPathComponent("index.json") }
    private let fm = FileManager.default

    public init(directory: URL, now: @escaping @Sendable () -> Date = { Date() }) throws {
        self.directory = directory
        self.now = now
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        items = try Self.loadIndex(in: directory, now: now)
    }

    public func imageURL(for id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).png") }
    public func thumbnailURL(for id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString)-thumb.png") }
    public func annotationsURL(for id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).annotations.json") }

    /// Đọc nét vẽ đã lưu. File hỏng được đổi tên (`.corrupt-<thời điểm>.json`) để không mất dữ liệu.
    public func loadDocument(for id: UUID) -> DocumentLoad {
        let url = annotationsURL(for: id)
        guard let data = try? Data(contentsOf: url) else { return .none }
        do {
            return .loaded(try AnnotationDocument.decode(data))
        } catch AnnotationDocument.DecodeError.unsupportedVersion(let v) {
            return .unsupported(v)
        } catch {
            let quarantine = FileNamer.uniqueURL(in: directory,
                                                 base: "\(id.uuidString).annotations.corrupt-\(Self.stamp(now()))", ext: "json")
            try? fm.moveItem(at: url, to: quarantine)
            return .corrupt
        }
    }

    /// Lưu kết quả chỉnh sửa. Ảnh gốc `<id>.png` không bao giờ bị ghi đè.
    public func saveEdited(id: UUID, rendered: CGImage, document: AnnotationDocument, exportedURL: URL?) throws {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        try document.encoded().write(to: annotationsURL(for: id), options: .atomic)
        let thumb = try ImageEncoder.thumbnail(from: rendered)
        try ImageEncoder.data(from: thumb, format: .png).write(to: thumbnailURL(for: id), options: .atomic)
        items[i].pixelWidth = rendered.width
        items[i].pixelHeight = rendered.height
        items[i].editedAt = Date(timeIntervalSince1970: now().timeIntervalSince1970.rounded(.down))
        if let exportedURL { items[i].exportedPath = exportedURL.path }
        try saveIndex()
    }

    public func add(image: CGImage, exportedURL: URL?) throws -> HistoryItem {
        // Làm tròn xuống giây để giá trị trong bộ nhớ trùng với giá trị ISO 8601 trên đĩa.
        let createdAt = Date(timeIntervalSince1970: now().timeIntervalSince1970.rounded(.down))
        let item = HistoryItem(id: UUID(), createdAt: createdAt, pixelWidth: image.width,
                               pixelHeight: image.height, exportedPath: exportedURL?.path)
        try ImageEncoder.data(from: image, format: .png).write(to: imageURL(for: item.id), options: .atomic)
        let thumb = try ImageEncoder.thumbnail(from: image)
        try ImageEncoder.data(from: thumb, format: .png).write(to: thumbnailURL(for: item.id), options: .atomic)
        items.insert(item, at: 0)
        try saveIndex()
        return item
    }

    public func setExportedURL(_ url: URL?, for id: UUID) throws {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].exportedPath = url?.path
        try saveIndex()
    }

    public func remove(_ id: UUID) throws {
        deleteFiles(of: id)
        items.removeAll { $0.id == id }
        try saveIndex()
    }

    public func removeAll() throws {
        items.forEach { deleteFiles(of: $0.id) }
        items.removeAll()
        try saveIndex()
    }

    /// Xoá các mục quá hạn theo chính sách lưu giữ. Trả về số mục đã xoá.
    @discardableResult
    public func purge(policy: RetentionPolicy) throws -> Int {
        guard let interval = policy.interval else { return 0 }
        let cutoff = now().addingTimeInterval(-interval)
        let expired = items.filter { $0.createdAt < cutoff }
        guard !expired.isEmpty else { return 0 }
        expired.forEach { deleteFiles(of: $0.id) }
        items.removeAll { $0.createdAt < cutoff }
        try saveIndex()
        return expired.count
    }

    // MARK: - Lưu trữ

    private func deleteFiles(of id: UUID) {
        try? fm.removeItem(at: imageURL(for: id))
        try? fm.removeItem(at: thumbnailURL(for: id))
        try? fm.removeItem(at: annotationsURL(for: id))
    }

    private func saveIndex() throws {
        try Self.encoder.encode(items).write(to: indexURL, options: .atomic)
    }

    private static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    private static func loadIndex(in directory: URL, now: () -> Date) throws -> [HistoryItem] {
        let url = directory.appendingPathComponent("index.json")
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let items = try? decoder.decode([HistoryItem].self, from: data) { return items }

        // Chỉ mục hỏng: cách ly để có thể xem lại, rồi dựng lại từ file ảnh.
        let quarantine = FileNamer.uniqueURL(in: directory, base: "index.corrupt-\(stamp(now()))", ext: "json")
        try FileManager.default.moveItem(at: url, to: quarantine)

        let items = try rebuild(in: directory)
        try encoder.encode(items).write(to: url, options: .atomic)
        return items
    }

    private static func stamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: date)
    }

    private static func rebuild(in directory: URL) throws -> [HistoryItem] {
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.creationDateKey])
        let items: [HistoryItem] = files.compactMap { file in
            guard file.pathExtension == "png", !file.lastPathComponent.hasSuffix("-thumb.png"),
                  let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  let src = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int,
                  let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
            let created = (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let rounded = Date(timeIntervalSince1970: created.timeIntervalSince1970.rounded(.down))
            return HistoryItem(id: id, createdAt: rounded, pixelWidth: w, pixelHeight: h, exportedPath: nil)
        }
        return items.sorted { $0.createdAt > $1.createdAt }
    }
}
