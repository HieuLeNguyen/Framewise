import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageFormat: String, CaseIterable, Sendable {
    case png, jpg
    public var fileExtension: String { rawValue }
    public var utType: UTType { self == .png ? .png : .jpeg }
}

public enum ImageEncoderError: Error { case cannotCreateDestination, finalizeFailed, cannotCreateThumbnail }

/// Mã hoá ảnh bằng ImageIO, không ghi metadata vị trí/thiết bị.
public enum ImageEncoder {
    public static func data(from image: CGImage, format: ImageFormat) throws -> Data {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, format.utType.identifier as CFString, 1, nil) else {
            throw ImageEncoderError.cannotCreateDestination
        }
        var props: [CFString: Any] = [:]
        if format == .jpg { props[kCGImageDestinationLossyCompressionQuality] = 0.9 }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ImageEncoderError.finalizeFailed }
        return out as Data
    }

    /// Ảnh thu nhỏ theo chiều rộng tối đa, giữ tỉ lệ, không phóng to ảnh nhỏ.
    public static func thumbnail(from image: CGImage, maxWidth: Int = 320) throws -> CGImage {
        guard image.width > maxWidth else { return image }
        let png = try data(from: image, format: .png)
        // MaxPixelSize giới hạn cạnh dài: với ảnh dọc phải tính theo chiều cao để chiều rộng ra đúng maxWidth.
        let maxSide = max(maxWidth, Int((Double(maxWidth) * Double(image.height) / Double(image.width)).rounded()))
        guard let src = CGImageSourceCreateWithData(png as CFData, nil),
              let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxSide,
                kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { throw ImageEncoderError.cannotCreateThumbnail }
        return thumb
    }
}
