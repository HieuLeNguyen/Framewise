import XCTest
import ImageIO
@testable import ChupCore

final class ImageEncoderTests: XCTestCase {
    /// Ảnh RGBA tô đỏ kích thước tuỳ ý.
    private func makeImage(width: Int, height: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    private func source(_ data: Data) -> CGImageSource {
        CGImageSourceCreateWithData(data as CFData, nil)!
    }

    func testPNGRoundTrip() throws {
        let data = try ImageEncoder.data(from: makeImage(width: 6, height: 4), format: .png)
        let src = source(data)
        XCTAssertEqual(CGImageSourceGetType(src) as String?, "public.png")
        let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
        XCTAssertEqual(img.width, 6)
        XCTAssertEqual(img.height, 4)
    }

    func testJPGRoundTrip() throws {
        let data = try ImageEncoder.data(from: makeImage(width: 6, height: 4), format: .jpg)
        XCTAssertEqual(CGImageSourceGetType(source(data)) as String?, "public.jpeg")
    }

    func testNoLocationOrDeviceMetadata() throws {
        for format in ImageFormat.allCases {
            let data = try ImageEncoder.data(from: makeImage(width: 6, height: 4), format: format)
            let props = CGImageSourceCopyPropertiesAtIndex(source(data), 0, nil) as? [CFString: Any] ?? [:]
            XCTAssertNil(props[kCGImagePropertyGPSDictionary], "\(format)")
            // ImageIO tự sinh EXIF kích thước/không gian màu khi đọc; ngoài 3 khoá này là rò rỉ metadata.
            let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
            let allowedExif: Set<String> = ["ColorSpace", "PixelXDimension", "PixelYDimension"]
            XCTAssertTrue(Set(exif.keys.map { $0 as String }).isSubset(of: allowedExif), "\(format): \(exif)")
            let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
            XCTAssertNil(tiff[kCGImagePropertyTIFFMake], "\(format)")
            XCTAssertNil(tiff[kCGImagePropertyTIFFModel], "\(format)")
        }
    }

    func testThumbnailMaxWidth() throws {
        let thumb = try ImageEncoder.thumbnail(from: makeImage(width: 1000, height: 500))
        XCTAssertEqual(thumb.width, 320)
        XCTAssertEqual(thumb.height, 160)
    }

    func testThumbnailPortrait() throws {
        let thumb = try ImageEncoder.thumbnail(from: makeImage(width: 500, height: 1000))
        XCTAssertEqual(thumb.width, 320)
        XCTAssertEqual(thumb.height, 640)
    }

    func testThumbnailDoesNotUpscale() throws {
        let thumb = try ImageEncoder.thumbnail(from: makeImage(width: 100, height: 50))
        XCTAssertEqual(thumb.width, 100)
        XCTAssertEqual(thumb.height, 50)
    }
}
