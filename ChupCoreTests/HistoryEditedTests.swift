import XCTest
import ImageIO
@testable import ChupCore

final class HistoryEditedTests: XCTestCase {
    private var dir: URL!
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("ChupEdited-\(UUID())")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func store(_ clock: Clock) throws -> HistoryStore { try HistoryStore(directory: dir, now: { clock.now }) }

    private func doc(for item: HistoryItem) -> AnnotationDocument {
        var d = AnnotationDocument(historyID: item.id, canvasSize: CGSize(width: item.pixelWidth, height: item.pixelHeight))
        d.annotations = [Annotation(kind: .rect(CGRect(x: 1, y: 2, width: 30, height: 40)), style: AnnotationStyle())]
        return d
    }

    func testSaveEditedKeepsOriginalAndWritesDocument() async throws {
        let clock = Clock(t0)
        let s = try store(clock)
        let item = try await s.add(image: RenderTestSupport.solid(400, 300, gray: 0.5), exportedURL: nil)
        let originalURL = await s.imageURL(for: item.id)
        let originalBytes = try Data(contentsOf: originalURL)

        clock.now = t0 + 60
        let edited = RenderTestSupport.solid(100, 60, gray: 0.2)
        let document = doc(for: item)
        try await s.saveEdited(id: item.id, rendered: edited, document: document,
                               exportedURL: URL(fileURLWithPath: "/tmp/Chụp sửa.png"))

        XCTAssertEqual(try Data(contentsOf: originalURL), originalBytes, "ảnh gốc không được đổi")
        let load = await s.loadDocument(for: item.id)
        XCTAssertEqual(load, .loaded(document))
        let first = await s.items.first
        let updated = try XCTUnwrap(first)
        XCTAssertEqual(updated.pixelWidth, 100)
        XCTAssertEqual(updated.pixelHeight, 60)
        XCTAssertEqual(updated.editedAt, t0 + 60)
        XCTAssertEqual(updated.exportedPath, "/tmp/Chụp sửa.png")
        let thumb = await s.thumbnailURL(for: item.id)
        let src = try XCTUnwrap(CGImageSourceCreateWithURL(thumb as CFURL, nil))
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        XCTAssertEqual(props?[kCGImagePropertyPixelWidth] as? Int, 100)
        // Đọc lại từ đĩa
        let reloaded = try await store(clock).items.first
        XCTAssertEqual(reloaded, updated)
    }

    func testLoadDocumentNoneCorruptUnsupported() async throws {
        let clock = Clock(t0)
        let s = try store(clock)
        let item = try await s.add(image: RenderTestSupport.solid(40, 30, gray: 0.5), exportedURL: nil)
        let none = await s.loadDocument(for: item.id)
        XCTAssertEqual(none, .none)

        let url = await s.annotationsURL(for: item.id)
        try Data("{hỏng".utf8).write(to: url)
        let corrupt = await s.loadDocument(for: item.id)
        XCTAssertEqual(corrupt, .corrupt)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertTrue(files.contains { $0.hasPrefix("\(item.id.uuidString).annotations.corrupt-") }, "\(files)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))

        var future = doc(for: item)
        future.version = 9
        try future.encoded().write(to: url)
        let unsupported = await s.loadDocument(for: item.id)
        XCTAssertEqual(unsupported, .unsupported(9))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "file của phiên bản mới không bị đổi tên")
    }

    func testOldIndexWithoutEditedAtStillLoads() async throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let json = #"[{"createdAt":"2027-01-15T08:00:00Z","id":"6006DD8D-106E-4A2E-8389-B1B027151929","pixelHeight":10,"pixelWidth":20}]"#
        try Data(json.utf8).write(to: dir.appendingPathComponent("index.json"))
        let items = try await store(Clock(t0)).items
        XCTAssertEqual(items.count, 1)
        XCTAssertNil(items[0].editedAt)
    }

    func testRemoveDeletesDocument() async throws {
        let s = try store(Clock(t0))
        let item = try await s.add(image: RenderTestSupport.solid(40, 30, gray: 0.5), exportedURL: nil)
        try await s.saveEdited(id: item.id, rendered: RenderTestSupport.solid(40, 30, gray: 0.1), document: doc(for: item), exportedURL: nil)
        let url = await s.annotationsURL(for: item.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        try await s.remove(item.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
