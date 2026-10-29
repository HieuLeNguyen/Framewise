import CoreGraphics
import Foundation
import ImageIO

public struct HistoryItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let pixelWidth: Int
    public let pixelHeight: Int
    public var exportedPath: String?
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
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmmss"
        let quarantine = FileNamer.uniqueURL(in: directory, base: "index.corrupt-\(stamp.string(from: now()))", ext: "json")
        try FileManager.default.moveItem(at: url, to: quarantine)

        let items = try rebuild(in: directory)
        try encoder.encode(items).write(to: url, options: .atomic)
        return items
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
