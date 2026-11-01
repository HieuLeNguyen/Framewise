import XCTest
@testable import ChupCore

final class OCRTilingTests: XCTestCase {
    func testShortImageIsOneTile() {
        XCTAssertEqual(OCRTiling.tiles(width: 1600, height: 2000), [OCRTile(y: 0, height: 2000, keep: 0..<2000)])
    }

    func testTallImageIsSplitWithOverlap() {
        let tiles = OCRTiling.tiles(width: 1600, height: 30_000, maxRatio: 2, overlap: 200)
        XCTAssertGreaterThan(tiles.count, 1)
        XCTAssertEqual(tiles.first?.y, 0)
        XCTAssertEqual(tiles.last.map { $0.y + $0.height }, 30_000)
        for tile in tiles { XCTAssertLessThanOrEqual(tile.height, 3200) }
        for (a, b) in zip(tiles, tiles.dropFirst()) {
            XCTAssertGreaterThanOrEqual(a.y + a.height - b.y, 200, "hai đoạn liền nhau phải chồng ít nhất 200 px")
            XCTAssertEqual(a.keep.upperBound, b.keep.lowerBound, "vùng giữ nối liền, không hở không trùng")
            // Ranh giới vùng giữ nằm giữa phần chồng, cách mép mỗi đoạn ít nhất nửa phần chồng.
            XCTAssertGreaterThanOrEqual(a.keep.upperBound - b.y, 100)
            XCTAssertGreaterThanOrEqual(a.y + a.height - a.keep.upperBound, 100)
        }
        XCTAssertEqual(tiles.first?.keep.lowerBound, 0)
        XCTAssertEqual(tiles.last?.keep.upperBound, 30_000)
    }

    func testNarrowImageUsesMinimumTileHeight() {
        // Ảnh rất hẹp: đoạn vẫn đủ cao so với phần chồng để tiến được.
        let tiles = OCRTiling.tiles(width: 100, height: 5000, maxRatio: 2, overlap: 200)
        XCTAssertEqual(tiles.last.map { $0.y + $0.height }, 5000)
        for tile in tiles { XCTAssertGreaterThanOrEqual(tile.height, 800) }
    }

    func testKeepsLineByMidpoint() {
        let tile = OCRTile(y: 3000, height: 3200, keep: 3100..<6100)
        XCTAssertTrue(tile.keeps(CGRect(x: 0, y: 3090, width: 10, height: 30)))   // giữa 3105
        XCTAssertFalse(tile.keeps(CGRect(x: 0, y: 6090, width: 10, height: 30)))  // giữa 6105
    }
}

final class OCRTilingDefaultTests: XCTestCase {
    func testDefaultRatioSplitsPhoneScreenshot() {
        // Ảnh iPhone 1179×2556 đã cao hơn 1,25 lần chiều rộng.
        let tiles = OCRTiling.tiles(width: 1179, height: 2556)
        XCTAssertEqual(tiles.count, 2)
        for tile in tiles { XCTAssertLessThanOrEqual(Double(tile.height), 1179 * 1.25 + 1) }
    }
}
