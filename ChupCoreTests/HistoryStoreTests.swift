import XCTest
import ImageIO
@testable import ChupCore

/// Đồng hồ giả để điều khiển thời gian trong kiểm thử.
final class Clock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

final class HistoryStoreTests: XCTestCase {
    private var dir: URL!
    private let day: TimeInterval = 86_400
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("ChupHistory-\(UUID())")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func makeImage(width: Int = 640, height: Int = 400) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0, green: 0.5, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    private func makeStore(_ clock: Clock) throws -> HistoryStore {
        try HistoryStore(directory: dir, now: { clock.now })
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    func testAddWritesImageThumbnailAndIndex() async throws {
        let store = try makeStore(Clock(t0))
        let item = try await store.add(image: makeImage(), exportedURL: nil)
        let imageURL = await store.imageURL(for: item.id)
        let thumbURL = await store.thumbnailURL(for: item.id)
        XCTAssertTrue(exists(imageURL))
        XCTAssertTrue(exists(thumbURL))
        XCTAssertTrue(exists(dir.appendingPathComponent("index.json")))
        let items = await store.items
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(item.pixelWidth, 640)
        XCTAssertEqual(item.pixelHeight, 400)
        XCTAssertEqual(item.createdAt, t0)
    }

    func testItemsNewestFirst() async throws {
        let clock = Clock(t0)
        let store = try makeStore(clock)
        let first = try await store.add(image: makeImage(), exportedURL: nil)
        clock.now = t0 + 10
        let second = try await store.add(image: makeImage(), exportedURL: nil)
        let ids = await store.items.map(\.id)
        XCTAssertEqual(ids, [second.id, first.id])
    }

    func testReloadFromDisk() async throws {
        let clock = Clock(t0)
        let store = try makeStore(clock)
        _ = try await store.add(image: makeImage(), exportedURL: URL(fileURLWithPath: "/tmp/a.png"))
        clock.now = t0 + 5
        _ = try await store.add(image: makeImage(), exportedURL: nil)
        let before = await store.items
        let after = try await makeStore(clock).items
        XCTAssertEqual(after, before)
    }

    func testRemoveDeletesFiles() async throws {
        let store = try makeStore(Clock(t0))
        let item = try await store.add(image: makeImage(), exportedURL: nil)
        let imageURL = await store.imageURL(for: item.id)
        let thumbURL = await store.thumbnailURL(for: item.id)
        try await store.remove(item.id)
        XCTAssertFalse(exists(imageURL))
        XCTAssertFalse(exists(thumbURL))
        let items = await store.items
        XCTAssertTrue(items.isEmpty)
        let reloaded = try await makeStore(Clock(t0)).items
        XCTAssertTrue(reloaded.isEmpty)
    }

    func testRemoveAll() async throws {
        let store = try makeStore(Clock(t0))
        _ = try await store.add(image: makeImage(), exportedURL: nil)
        _ = try await store.add(image: makeImage(), exportedURL: nil)
        try await store.removeAll()
        let items = await store.items
        XCTAssertTrue(items.isEmpty)
        let pngs = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".png") }
        XCTAssertTrue(pngs.isEmpty)
    }

    func testPurgeRemovesOnlyExpired() async throws {
        let clock = Clock(t0)
        let store = try makeStore(clock)
        let old = try await store.add(image: makeImage(), exportedURL: nil)
        clock.now = t0 + 25 * day
        let recent = try await store.add(image: makeImage(), exportedURL: nil)
        clock.now = t0 + 31 * day
        let removed = try await store.purge(policy: .days30)
        XCTAssertEqual(removed, 1)
        let ids = await store.items.map(\.id)
        XCTAssertEqual(ids, [recent.id])
        let oldURL = await store.imageURL(for: old.id)
        XCTAssertFalse(exists(oldURL))
    }

    func testPurgeForeverKeepsAll() async throws {
        let clock = Clock(t0)
        let store = try makeStore(clock)
        _ = try await store.add(image: makeImage(), exportedURL: nil)
        clock.now = t0 + 1000 * day
        let removed = try await store.purge(policy: .forever)
        XCTAssertEqual(removed, 0)
        let count = await store.items.count
        XCTAssertEqual(count, 1)
    }

    func testCorruptIndexIsQuarantinedAndRebuilt() async throws {
        let clock = Clock(t0)
        let store = try makeStore(clock)
        let a = try await store.add(image: makeImage(width: 640, height: 400), exportedURL: nil)
        let b = try await store.add(image: makeImage(width: 300, height: 200), exportedURL: nil)
        try Data("{hỏng".utf8).write(to: dir.appendingPathComponent("index.json"))
        // Một file lạ không phải UUID phải bị bỏ qua
        try Data().write(to: dir.appendingPathComponent("lạ.png"))

        let rebuilt = try makeStore(clock)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertTrue(files.contains { $0.hasPrefix("index.corrupt-") && $0.hasSuffix(".json") }, "\(files)")
        let items = await rebuilt.items
        XCTAssertEqual(Set(items.map(\.id)), [a.id, b.id])
        let sizes = Dictionary(uniqueKeysWithValues: items.map { ($0.id, [$0.pixelWidth, $0.pixelHeight]) })
        XCTAssertEqual(sizes[a.id], [640, 400])
        XCTAssertEqual(sizes[b.id], [300, 200])
        // Chỉ mục mới đã được ghi lại và đọc được
        let reloaded = try await makeStore(clock).items
        XCTAssertEqual(reloaded, items)
    }

    func testSetExportedURL() async throws {
        let store = try makeStore(Clock(t0))
        let item = try await store.add(image: makeImage(), exportedURL: nil)
        try await store.setExportedURL(URL(fileURLWithPath: "/tmp/Chụp.png"), for: item.id)
        let path = try await makeStore(Clock(t0)).items.first?.exportedPath
        XCTAssertEqual(path, "/tmp/Chụp.png")
    }
}
