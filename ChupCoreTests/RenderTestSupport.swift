import CoreGraphics
@testable import ChupCore

/// Ảnh nền đồng màu và đọc pixel (gốc trên-trái) cho các test bộ vẽ.
enum RenderTestSupport {
    static func solid(_ w: Int, _ h: Int, gray: CGFloat) -> CGImage {
        let ctx = context(w, h)
        ctx.setFillColor(CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()!
    }

    /// Bàn cờ đen/trắng, mỗi ô `cell` pixel.
    static func checker(_ w: Int, _ h: Int, cell: Int) -> CGImage {
        let ctx = context(w, h)
        for y in stride(from: 0, to: h, by: cell) {
            for x in stride(from: 0, to: w, by: cell) {
                let white = ((x / cell) + (y / cell)) % 2 == 0
                ctx.setFillColor(CGColor(srgbRed: white ? 1 : 0, green: white ? 1 : 0, blue: white ? 1 : 0, alpha: 1))
                ctx.fill(CGRect(x: x, y: y, width: cell, height: cell))
            }
        }
        return ctx.makeImage()!
    }

    static func context(_ w: Int, _ h: Int) -> CGContext {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    /// Pixel RGBA 0…255 tại (x, y) với gốc trên-trái.
    static func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let ctx = context(image.width, image.height)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let p = ctx.data!.assumingMemoryBound(to: UInt8.self)
        let i = (y * image.width + x) * 4
        return (Int(p[i]), Int(p[i + 1]), Int(p[i + 2]), Int(p[i + 3]))
    }

    static func isRed(_ p: (r: Int, g: Int, b: Int, a: Int)) -> Bool { p.r > 200 && p.g < 100 && p.b < 100 }
    static func isGray(_ p: (r: Int, g: Int, b: Int, a: Int)) -> Bool {
        abs(p.r - 128) < 12 && abs(p.g - 128) < 12 && abs(p.b - 128) < 12
    }
}
