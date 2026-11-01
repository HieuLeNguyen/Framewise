#if DEBUG
import AppKit
import ChupCore
import CoreText

/// Kiểm tra rủi ro đợt E (CHUP_SELFTEST=scroll-probe), xoá sau khi xong E1:
/// luồng khung vùng (nhịp, định dạng, không con trỏ, không cửa sổ Chụp, màu), tín hiệu hàng,
/// rồi ảnh 1 600×30 000 px trong trình chỉnh sửa và nhận dạng chữ.
@MainActor
enum ScrollProbe {
    private final class Stats: @unchecked Sendable {
        var times: [Double] = []
        var signatureMs: [Double] = []
        var format: OSType = 0
        var size = (0, 0)
        var last: CVPixelBuffer?
    }

    private static var timer: Timer?

    static func run(history: HistoryStore?, editors: EditorCoordinator?) async {
        guard let screen = NSScreen.screens.first, let id = screen.displayID else { return }
        let frame = CGRect(x: screen.visibleFrame.minX + 100, y: screen.visibleFrame.maxY - 600, width: 400, height: 500)
        let window = sampleWindow(frame)
        // Panel đỏ của Chụp đè góc dưới-phải vùng: không được lọt vào khung.
        let cover = NSPanel(contentRect: CGRect(x: frame.maxX - 130, y: frame.minY + 20, width: 110, height: 80),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        cover.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        cover.backgroundColor = .systemRed
        cover.isReleasedWhenClosed = false
        cover.orderFrontRegardless()
        CaptureEngine.selftestVisibleWindows = [CGWindowID(window.windowNumber)]
        try? await Task.sleep(for: .milliseconds(400))

        let rect = CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
        let source = ScrollFrameSource()
        let stats = Stats()
        source.onFrame = { buffer in
            stats.times.append(CACurrentMediaTime())
            stats.format = CVPixelBufferGetPixelFormatType(buffer)
            stats.size = (CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer))
            let t0 = CACurrentMediaTime()
            _ = signature(buffer)
            stats.signatureMs.append((CACurrentMediaTime() - t0) * 1000)
            stats.last = buffer
        }
        let engine = CaptureEngine()
        let saved = CGEvent(source: nil)?.location ?? .zero
        do {
            _ = try await source.start(display: id, rect: rect, engine: engine)
        } catch {
            selftest("scroll-probe: LỖI start \(error)")
            return
        }
        // Con trỏ giữa nửa phải vùng (toạ độ toàn cục gốc trên-trái), trả lại chỗ cũ sau đó.
        CGWarpMouseCursorPosition(CGPoint(x: frame.midX + 80, y: screen.frame.maxY - frame.midY))
        try? await Task.sleep(for: .seconds(3))
        await source.stop()
        CGWarpMouseCursorPosition(saved)
        let snapshot = source.queue.sync { (stats.times, stats.signatureMs, stats.format, stats.size, stats.last) }
        let (times, sigMs, format, size, last) = snapshot
        let gaps = zip(times.dropFirst(), times).map { ($0 - $1) * 1000 }
        selftest("scroll-probe: \(times.count) khung, cách trung bình \(Int(gaps.reduce(0, +) / Double(max(gaps.count, 1)))) ms, "
                 + "nhỏ nhất \(Int(gaps.min() ?? 0)) ms, kích thước \(size.0)×\(size.1), BGRA=\(format == kCVPixelFormatType_32BGRA)")
        selftest("scroll-probe: tín hiệu hàng trung bình \(String(format: "%.2f", sigMs.reduce(0, +) / Double(max(sigMs.count, 1)))) ms (Debug, chưa tối ưu)")

        if let last {
            let (red, other) = leaks(last)
            selftest("scroll-probe: nửa phải — điểm đỏ (panel) \(red), điểm lạ (con trỏ) \(other)")
            if let (filter, scale) = try? await engine.regionFilter(display: id),
               let still = try? await engine.captureRegion(rect, filter: filter, scale: scale) {
                let x = size.0 * 3 / 4, y = 10
                let a = pixel(last, x: x, y: y), b = pixel(still, x: x, y: y)
                selftest("scroll-probe: màu khung \(a) / ảnh chụp \(b)")
            }
        }
        timer?.invalidate()
        window.orderOut(nil)
        cover.orderOut(nil)
        CaptureEngine.selftestVisibleWindows = []

        await tallImage(history: history, editors: editors)
        selftest("scroll-probe: xong")
    }

    /// 64 mẫu xám mỗi hàng, bỏ 4 % mép — như `RowSignature` sẽ làm.
    nonisolated static func signature(_ buffer: CVPixelBuffer) -> [UInt8] {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return [] }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let margin = w * 4 / 100
        let cols = (0..<64).map { margin + ($0 * (w - 2 * margin - 1)) / 63 }
        var out = [UInt8](repeating: 0, count: h * 64)
        let p = base.assumingMemoryBound(to: UInt8.self)
        out.withUnsafeMutableBufferPointer { o in
            for y in 0..<h {
                let row = p + y * stride
                for (i, x) in cols.enumerated() {
                    let px = row + x * 4
                    o[y * 64 + i] = UInt8((77 * Int(px[2]) + 150 * Int(px[1]) + 29 * Int(px[0])) >> 8)
                }
            }
        }
        return out
    }

    /// Đếm điểm đỏ và điểm khác màu nền ở nửa phải khung.
    private static func leaks(_ buffer: CVPixelBuffer) -> (Int, Int) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return (0, 0) }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let p = base.assumingMemoryBound(to: UInt8.self)
        let bg = (p + 10 * stride + (w * 3 / 4) * 4)
        let (b0, g0, r0) = (Int(bg[0]), Int(bg[1]), Int(bg[2]))
        var red = 0, other = 0
        for y in 0..<h {
            for x in (w / 2)..<w {
                let px = p + y * stride + x * 4
                let (b, g, r) = (Int(px[0]), Int(px[1]), Int(px[2]))
                if r > 200 && g < 90 && b < 90 { red += 1 } else if abs(r - r0) + abs(g - g0) + abs(b - b0) > 30 { other += 1 }
            }
        }
        return (red, other)
    }

    private static func pixel(_ buffer: CVPixelBuffer, x: Int, y: Int) -> String {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return "-" }
        let px = base.assumingMemoryBound(to: UInt8.self) + y * CVPixelBufferGetBytesPerRow(buffer) + x * 4
        return "\(px[2]),\(px[1]),\(px[0])"
    }

    private static func pixel(_ image: CGImage, x: Int, y: Int) -> String {
        var px = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return "-" }
        ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return "\(px[0]),\(px[1]),\(px[2])"
    }

    private static func sampleWindow(_ frame: CGRect) -> NSWindow {
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        let content = NSView(frame: CGRect(origin: .zero, size: frame.size))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.systemBlue.cgColor
        let square = NSView(frame: CGRect(x: 20, y: 0, width: 80, height: 80))
        square.wantsLayer = true
        square.layer?.backgroundColor = NSColor.systemYellow.cgColor
        content.addSubview(square)
        window.contentView = content
        window.orderFrontRegardless()
        var y: CGFloat = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { _ in
            MainActor.assumeIsolated {
                y = (y + 6).truncatingRemainder(dividingBy: frame.height - 80)
                square.frame.origin.y = y
            }
        }
        return window
    }

    /// Ảnh 1 600×30 000 px đầy chữ: thêm vào lịch sử, mở trình chỉnh sửa, nhận dạng chữ.
    private static func tallImage(history: HistoryStore?, editors: EditorCoordinator?) async {
        guard let history, let editors,
              let ctx = CGContext(data: nil, width: 1600, height: 30_000, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let t0 = CACurrentMediaTime()
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 1600, height: 30_000))
        for n in 0..<500 {
            let y = 30_000 - 60 * (n + 1)
            ctx.setFillColor(CGColor(srgbRed: CGFloat(n % 7) / 7, green: 0.5, blue: CGFloat(n % 3) / 3, alpha: 1))
            ctx.fill(CGRect(x: 0, y: y, width: 16, height: 60))
            ctx.textPosition = CGPoint(x: 40, y: y + 18)
            let text = TextLayout.attributed("Dòng \(n + 1): The quick brown fox jumps over the lazy dog", fontSize: 28,
                                             color: CGColor(gray: 0.1, alpha: 1))
            CTLineDraw(CTLineCreateWithAttributedString(text), ctx)
        }
        guard let image = ctx.makeImage() else { return }
        selftest("scroll-probe: vẽ ảnh cao \(ms(t0)) ms, bộ nhớ \(footprintMB()) MB")

        let t1 = CACurrentMediaTime()
        guard let item = try? await history.add(image: image, exportedURL: nil) else {
            selftest("scroll-probe: LỖI lưu lịch sử")
            return
        }
        selftest("scroll-probe: lưu lịch sử \(ms(t1)) ms")
        let t2 = CACurrentMediaTime()
        await editors.open(item.id)
        selftest("scroll-probe: mở trình chỉnh sửa \(ms(t2)) ms, bộ nhớ \(footprintMB()) MB")
        try? await Task.sleep(for: .seconds(2))
        selftest("scroll-probe: sau 2 giây bộ nhớ \(footprintMB()) MB")

        let t3 = CACurrentMediaTime()
        do {
            let lines = try await TextRecognizer.recognize(image)
            let sample = lines.prefix(2).map(\.text) + lines.suffix(1).map(\.text)
            let exact = lines.filter { $0.text.hasSuffix("The quick brown fox jumps over the lazy dog") }.count
            selftest("scroll-probe: nhận dạng \(lines.count) dòng (đúng hẳn \(exact)/500) trong \(ms(t3)) ms, mẫu \(sample), bộ nhớ \(footprintMB()) MB")
        } catch {
            selftest("scroll-probe: LỖI nhận dạng \(error)")
        }
        try? await history.remove(item.id)
    }

    private static func ms(_ t: CFTimeInterval) -> Int { Int((CACurrentMediaTime() - t) * 1000) }

    private static func footprintMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }
}
#endif
