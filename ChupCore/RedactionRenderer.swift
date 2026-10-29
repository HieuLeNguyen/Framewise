import CoreGraphics
import CoreImage

struct RedactKey: Hashable {
    let rect: CGRect
    let mode: RedactMode
    let base: ObjectIdentifier
}

extension AnnotationRenderer {
    private static let ciContext = CIContext(options: [.cacheIntermediates: false])

    /// Vùng che luôn tính từ ảnh gốc, không từ ảnh đã có nét vẽ.
    func redact(_ a: Annotation, base: CGImage, canvasSize: CGSize, in ctx: CGContext) {
        guard case let .redact(r) = a.kind else { return }
        let rect = r.standardized.integral.intersection(CGRect(origin: .zero, size: canvasSize))
        guard !rect.isNull, rect.width >= 1, rect.height >= 1 else { return }

        if a.style.redactMode == .solid {
            ctx.setFillColor(a.style.color.cgColor)
            ctx.fill(rect)
            return
        }
        guard let image = cachedRedaction(rect: rect, mode: a.style.redactMode, base: base) else { return }
        Self.drawImage(image, in: rect, ctx: ctx)
    }

    private func cachedRedaction(rect: CGRect, mode: RedactMode, base: CGImage) -> CGImage? {
        let key = RedactKey(rect: rect, mode: mode, base: ObjectIdentifier(base))
        lock.lock()
        if let hit = redactCache[key] { lock.unlock(); return hit }
        lock.unlock()

        guard let crop = base.cropping(to: rect) else { return nil }
        let result = mode == .blur ? Self.blur(crop) : Self.pixelate(crop)

        lock.lock()
        defer { lock.unlock() }
        redactComputeCount += 1
        if let result {
            redactCache[key] = result
            redactOrder.append(key)
            if redactOrder.count > redactCacheLimit { redactCache[redactOrder.removeFirst()] = nil }
        }
        return result
    }

    /// Ô vuông cạnh `max(12, cạnh ngắn / 20)`, lưới bắt đầu đúng ở góc vùng.
    static func pixelate(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        let cell = max(12, min(w, h) / 20)
        let sw = max(1, Int((Double(w) / Double(cell)).rounded(.up)))
        let sh = max(1, Int((Double(h) / Double(cell)).rounded(.up)))
        guard let small = makeContext(width: sw, height: sh), let big = makeContext(width: w, height: h) else { return nil }
        // Thu nhỏ sao cho mỗi pixel nhỏ ứng đúng một ô `cell` (ô cuối có thể tràn ra ngoài vùng)
        small.interpolationQuality = .medium
        small.draw(image, in: CGRect(x: 0, y: CGFloat(sh) - CGFloat(h) / CGFloat(cell),
                                     width: CGFloat(w) / CGFloat(cell), height: CGFloat(h) / CGFloat(cell)))
        guard let smallImage = small.makeImage() else { return nil }
        big.interpolationQuality = .none
        big.draw(smallImage, in: CGRect(x: 0, y: CGFloat(h) - CGFloat(sh * cell), width: CGFloat(sw * cell), height: CGFloat(sh * cell)))
        return big.makeImage()
    }

    /// Làm mờ Gauss mạnh; kẹp mép trước để viền không bị trong suốt.
    static func blur(_ image: CGImage) -> CGImage? {
        let input = CIImage(cgImage: image)
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: 24).cropped(to: input.extent)
        return ciContext.createCGImage(output, from: input.extent, format: .RGBA8,
                                       colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    }
}
