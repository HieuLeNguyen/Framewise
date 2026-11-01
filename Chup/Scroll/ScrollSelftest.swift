#if DEBUG
import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Tự kiểm thử chụp cuộn.
/// - `CHUP_SELFTEST=scroll`: cửa sổ mẫu 500×600 điểm (header hồng dính 44 điểm, tài liệu 5 000 điểm, mỗi dòng 40 điểm
///   có dải màu riêng ở mép trái), tự cuộn bằng mã (có một lần cuộn lên), rồi kiểm ảnh ghép: chiều cao, số header,
///   màu dải mép trái từng hàng.
/// - `CHUP_SELFTEST=scroll-region`, `CHUP_SELFTEST_RECT=x,y,w,h` (điểm, toạ độ toàn cục
///   gốc trên-trái màn hình chính, màn hình nào cũng được),
///   `CHUP_SELFTEST_SECONDS=n`: chụp vùng đó trong n giây (cuộn từ ngoài), ghi ảnh ra tmp/scroll-result.png.
/// - `CHUP_SELFTEST=scroll-text`, `CHUP_SELFTEST_SECONDS=n`: cửa sổ chữ thật (NSTextView, nền tối, 400 dòng đánh số,
///   nội dung lặp chu kỳ 260 dòng) nằm trên cùng; ghi khung cửa sổ vào log để cuộn từ ngoài bằng sự kiện chuột thật.
///   Hết giờ thì đọc chữ trên ảnh ghép và kiểm số dòng liên tục, không lặp, không hở.
@MainActor
enum ScrollSelftest {
    private static let rowHeight: CGFloat = 40
    private static let headerHeight: CGFloat = 44
    private static let size = CGSize(width: 500, height: 600)
    /// Bảng 11 màu (số nguyên tố để chu kỳ dài); không màu nào gần màu hồng của header.
    nonisolated private static let palette: [(Double, Double, Double)] = [
        (0.85, 0.2, 0.2), (0.2, 0.6, 0.2), (0.2, 0.3, 0.8), (0.85, 0.6, 0.1), (0.1, 0.6, 0.6), (0.5, 0.3, 0.1),
        (0.4, 0.4, 0.4), (0.6, 0.8, 0.2), (0.3, 0.1, 0.5), (0.1, 0.2, 0.3), (0.8, 0.5, 0.4),
    ]

    static func run(_ scroll: ScrollCaptureController?) async {
        guard let scroll, let screen = NSScreen.screens.first, let id = screen.displayID else { return }
        let frame = CGRect(x: screen.visibleFrame.minX + 120, y: screen.visibleFrame.maxY - size.height - 60,
                           width: size.width, height: size.height)
        let (window, scrollView) = sampleWindow(frame)
        CaptureEngine.selftestVisibleWindows = [CGWindowID(window.windowNumber)]
        try? await Task.sleep(for: .milliseconds(400))

        var result: CGImage?
        scroll.selftestImage = { result = $0 }
        await scroll.begin(.init(displayID: id,
                                 rect: CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY,
                                              width: frame.width, height: frame.height),
                                 cocoaFrame: frame))
        try? await Task.sleep(for: .milliseconds(600))
        let steps: [CGFloat] = Array(repeating: 120, count: 8) + [-240] + Array(repeating: 120, count: 10) + [80]
        var y: CGFloat = 0
        for (i, step) in steps.enumerated() {
            y += step
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: y))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            try? await Task.sleep(for: .milliseconds(250))
            if i == 6, let snap = scroll.selftestPanel?.snapshot() { write(snap, "scroll-panel.png") }
        }
        try? await Task.sleep(for: .milliseconds(600))
        await scroll.finish()
        scroll.selftestImage = nil
        window.orderOut(nil)
        CaptureEngine.selftestVisibleWindows = []
        guard let result else {
            selftest("scroll selftest: LỖI không có ảnh")
            return
        }
        check(result, scale: screen.backingScaleFactor, scrolled: y)
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST_KEEP"] == "1" { write(result, "scroll-result.png") }
        selftest("scroll selftest: xong")
    }

    static func runRegion(_ scroll: ScrollCaptureController?) async {
        let env = ProcessInfo.processInfo.environment
        guard let scroll, let main = NSScreen.screens.first,
              let v = env["CHUP_SELFTEST_RECT"]?.split(separator: ",").compactMap({ Double($0) }), v.count == 4 else { return }
        let seconds = env["CHUP_SELFTEST_SECONDS"].flatMap(Double.init) ?? 8
        // Toạ độ toàn cục gốc trên-trái màn hình chính → Cocoa → màn hình chứa vùng.
        let cocoa = CGRect(x: v[0], y: main.frame.maxY - v[1] - v[3], width: v[2], height: v[3])
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: cocoa.midX, y: cocoa.midY)) }),
              let id = screen.displayID else { return }
        let rect = CGRect(x: cocoa.minX - screen.frame.minX, y: screen.frame.maxY - cocoa.maxY, width: cocoa.width, height: cocoa.height)
        var result: CGImage?
        scroll.selftestImage = { result = $0 }
        try? await Task.sleep(for: .seconds(1))
        await scroll.begin(.init(displayID: id, rect: rect, cocoaFrame: cocoa))
        try? await Task.sleep(for: .seconds(seconds))
        await scroll.finish()
        scroll.selftestImage = nil
        if let result { write(result, "scroll-result.png") }
        selftest("scroll-region: xong \(result.map { "\($0.width)×\($0.height)" } ?? "không có ảnh")")
    }

    static func runText(_ scroll: ScrollCaptureController?) async {
        let env = ProcessInfo.processInfo.environment
        guard let scroll, let screen = NSScreen.screens.first, let id = screen.displayID else { return }
        let seconds = env["CHUP_SELFTEST_SECONDS"].flatMap(Double.init) ?? 12
        let frame = CGRect(x: screen.visibleFrame.minX + 100, y: screen.visibleFrame.maxY - 420 - 100, width: 620, height: 420)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        window.appearance = NSAppearance(named: .darkAqua)
        let textScroll = NSTextView.scrollableTextView()
        textScroll.frame = CGRect(origin: .zero, size: frame.size)
        let text = textScroll.documentView as! NSTextView
        text.isEditable = false
        text.isSelectable = false
        text.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        text.string = sampleText()
        window.contentView = textScroll
        window.orderFrontRegardless()
        CaptureEngine.selftestVisibleWindows = [CGWindowID(window.windowNumber)]
        // Toạ độ toàn cục gốc trên-trái, để công cụ ngoài đặt con trỏ vào giữa cửa sổ.
        selftest("scroll-text: cửa sổ \(Int(frame.minX)),\(Int(screen.frame.maxY - frame.maxY)),\(Int(frame.width)),\(Int(frame.height))")
        var result: CGImage?
        scroll.selftestImage = { result = $0 }
        try? await Task.sleep(for: .milliseconds(500))
        await scroll.begin(.init(displayID: id,
                                 rect: CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY,
                                              width: frame.width, height: frame.height),
                                 cocoaFrame: frame))
        try? await Task.sleep(for: .seconds(seconds))
        await scroll.finish()
        scroll.selftestImage = nil
        window.orderOut(nil)
        CaptureEngine.selftestVisibleWindows = []
        guard let result else {
            selftest("scroll-text: LỖI không có ảnh")
            return
        }
        if env["CHUP_SELFTEST_KEEP"] == "1" { write(result, "scroll-result.png") }
        let lines = (try? await TextRecognizer.recognize(result)) ?? []
        // Chỉ lấy dòng mở đầu bằng "NNN." (dòng bị ngắt thì không có số). Ghép sai thì số lùi lại hoặc nhảy cóc nhiều.
        let numbers = lines.sorted { $0.rect.minY < $1.rect.minY }.compactMap { line -> Int? in
            guard let match = line.text.firstMatch(of: /^\s*(\d{3})\./) else { return nil }
            return Int(match.1)
        }
        let pairs = zip(numbers, numbers.dropFirst())
        let backwards = pairs.filter { $1 <= $0 }
        let missing = pairs.reduce(0) { $0 + max(0, $1.1 - $1.0 - 1) }
        selftest("scroll-text: ảnh \(result.width)×\(result.height), đọc được dòng \(numbers.first ?? 0)…\(numbers.last ?? 0) "
                 + "(\(numbers.count) số), lùi \(backwards.count)\(backwards.prefix(5).map { " \($0)→\($1)" }.joined()), thiếu \(missing)")

        selftest("scroll-text: xong")
    }

    /// 400 dòng "NNN. …", nội dung sau số dòng lặp lại mỗi 260 dòng (như log hay code lặp).
    private static func sampleText() -> String {
        let words = "ghép ảnh cuộn trang dài kiểm thử TextEdit Chụp màn hình nội dung mẫu dòng chữ tiếng Việt có dấu".split(separator: " ")
        return (1...400).map { i in
            let n = 6 + (i * 7) % 13
            return String(format: "%03d. ", i) + (0..<n).map { words[(i * 3 + $0) % words.count] }.joined(separator: " ")
        }.joined(separator: "\n")
    }

    /// Chiều cao = (600 + quãng cuộn) × scale; đúng một header; dải mép trái từng hàng đúng màu dòng.
    private static func check(_ image: CGImage, scale: CGFloat, scrolled: CGFloat) {
        let expected = Int(((size.height + scrolled) * scale).rounded())
        selftest("scroll selftest: ảnh \(image.width)×\(image.height), mong đợi cao \(expected), lệch \(image.height - expected) px")
        let w = image.width, h = image.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let x = Int(4 * scale)
        func rgb(_ row: Int) -> (Int, Int, Int) {
            let i = (row * w + x) * 4
            return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
        }
        // Header hồng: đếm các đoạn liền ≥ 10 px.
        var headers = 0, run = 0
        for row in 0..<h {
            let (r, g, b) = rgb(row)
            if r > 235 && g < 40 && b > 215 { run += 1 } else {
                if run >= 10 { headers += 1 }
                run = 0
            }
        }
        if run >= 10 { headers += 1 }
        // Dải màu từng dòng.
        let headerPx = Int((headerHeight * scale).rounded())
        var checked = 0, wrong = 0, firstWrong: Int?
        for row in headerPx..<h {
            let docY = CGFloat(row - headerPx) / scale
            let within = docY.truncatingRemainder(dividingBy: rowHeight)
            guard within >= 1, within <= rowHeight - 1 else { continue }
            let (er, eg, eb) = palette[Int(docY / rowHeight) % palette.count]
            let (r, g, b) = rgb(row)
            checked += 1
            if abs(r - Int(er * 255)) > 14 || abs(g - Int(eg * 255)) > 14 || abs(b - Int(eb * 255)) > 14 {
                wrong += 1
                if firstWrong == nil { firstWrong = row }
            }
        }
        selftest("scroll selftest: header \(headers) lần; dải màu sai \(wrong)/\(checked) hàng"
                 + (firstWrong.map { ", hàng sai đầu tiên \($0)" } ?? ""))
    }

    private static func sampleWindow(_ frame: CGRect) -> (NSWindow, NSScrollView) {
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Nổi trên cửa sổ người dùng để không chụp nhầm nội dung của họ.
        window.level = .statusBar
        let content = NSView(frame: CGRect(origin: .zero, size: frame.size))
        let header = NSView(frame: CGRect(x: 0, y: frame.height - headerHeight, width: frame.width, height: headerHeight))
        header.wantsLayer = true
        header.layer?.backgroundColor = CGColor(srgbRed: 1, green: 0, blue: 1, alpha: 1)
        let scrollView = NSScrollView(frame: CGRect(x: 0, y: 0, width: frame.width, height: frame.height - headerHeight))
        scrollView.hasVerticalScroller = false
        scrollView.drawsBackground = false
        scrollView.documentView = DocumentView(frame: CGRect(x: 0, y: 0, width: frame.width, height: 5000))
        content.addSubview(scrollView)
        content.addSubview(header)
        window.contentView = content
        window.orderFrontRegardless()
        return (window, scrollView)
    }

    private final class DocumentView: NSView {
        override var isFlipped: Bool { true }

        override func draw(_ dirtyRect: NSRect) {
            let first = Int(dirtyRect.minY / rowHeight), last = Int(dirtyRect.maxY / rowHeight)
            let font = NSFont.systemFont(ofSize: 15)
            for n in max(first, 0)...last {
                let y = CGFloat(n) * rowHeight
                NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1).setFill()
                if n % 2 == 1 { NSColor(srgbRed: 0.94, green: 0.94, blue: 0.94, alpha: 1).setFill() }
                CGRect(x: 0, y: y, width: bounds.width, height: rowHeight).fill()
                let (r, g, b) = palette[n % palette.count]
                NSColor(srgbRed: r, green: g, blue: b, alpha: 1).setFill()
                CGRect(x: 0, y: y, width: 8, height: rowHeight).fill()
                ("Dòng \(n + 1) — nội dung mẫu để ghép ảnh cuộn" as NSString)
                    .draw(at: CGPoint(x: 20, y: y + 11), withAttributes: [.font: font, .foregroundColor: NSColor.black])
            }
        }
    }

    private static func write(_ image: CGImage, _ name: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
        selftest("scroll selftest: ghi \(name)")
    }
}
#endif
