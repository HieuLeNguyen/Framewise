#if DEBUG
import AppKit
import AVFoundation
import ChupCore
import ImageIO

/// Tự kiểm thử quay (CHUP_SELFTEST=record): cửa sổ mẫu có ô vàng chạy ngang, quay 3 giây đúng vùng đó,
/// giả lập 2 cú bấm, rồi đọc lại file; thẻ video vào chồng, xuất GIF từ thẻ.
/// Có `trim` (CHUP_SELFTEST=trim): mở cửa sổ cắt thay vì GIF từ thẻ, đặt đoạn 0,5–2,5 giây, xuất GIF rồi MP4.
/// CHUP_SELFTEST_COUNTDOWN=0 bỏ đếm ngược; CHUP_SELFTEST_KEEP=1 giữ file.
@MainActor
enum RecordSelftest {
    private static var sample: NSWindow?
    private static var timer: Timer?

    static func run(_ record: RecordController, overlay: QuickOverlayController,
                    trim: ((CardModel) -> TrimWindowController?)? = nil) async {
        let env = ProcessInfo.processInfo.environment
        guard let screen = NSScreen.screens.first, let id = screen.displayID else { return }
        let frame = CGRect(x: screen.visibleFrame.minX + 100, y: screen.visibleFrame.maxY - 360 - 100, width: 640, height: 360)
        let window = sampleWindow(frame)
        CaptureEngine.selftestVisibleWindows = [CGWindowID(window.windowNumber)]
        try? await Task.sleep(for: .milliseconds(400))

        let area = RecordController.Area(
            displayID: id,
            rect: CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY, width: frame.width, height: frame.height),
            cocoaFrame: frame, screenFrame: screen.frame)
        let previous = record.onFinished
        var ripples: [Double] = []
        var started = Date()
        record.onFinished = { clip, result in
            previous?(clip, result)
            Task {
                timer?.invalidate()
                window.orderOut(nil)
                await inspect(clip.url, ripples: ripples)
                var made: [URL] = []
                if let trim {
                    made = await checkTrim(overlay, open: trim)
                } else if let gif = await checkCard(overlay) {
                    made = [gif]
                }
                if env["CHUP_SELFTEST_KEEP"] != "1" {
                    try? FileManager.default.removeItem(at: clip.url)
                    made.forEach { try? FileManager.default.removeItem(at: $0) }
                }
                selftest("record selftest: xong")
            }
        }
        Task {
            while !record.isRecording { try? await Task.sleep(for: .milliseconds(20)) }
            started = Date()
            for offset in [CGPoint(x: 200, y: 120), CGPoint(x: 440, y: 240)] {
                try? await Task.sleep(for: .seconds(1))
                record.ripple?.ripple(at: CGPoint(x: frame.minX + offset.x, y: frame.minY + offset.y))
                ripples.append(Date().timeIntervalSince(started))
            }
            try? await Task.sleep(for: .seconds(1))
            await record.stop()
        }
        await record.begin(area, countdown: env["CHUP_SELFTEST_COUNTDOWN"] != "0")
    }

    /// Thẻ video trên cùng chồng; rê chuột cho hiện nút, rồi bấm GIF và chờ xong. Trả về file GIF.
    private static func checkCard(_ overlay: QuickOverlayController) async -> URL? {
        for _ in 0..<50 where overlay.selftestTop?.video == nil { try? await Task.sleep(for: .milliseconds(100)) }
        guard let card = overlay.selftestTop, let clip = card.video else {
            selftest("record selftest: LỖI không có thẻ video")
            return nil
        }
        selftest("record selftest: thẻ video \(DurationFormat.string(clip.duration)), thẻ \(card.cardSize)")
        try? await Task.sleep(for: .seconds(1.5))
        overlay.selftestHover(true)
        overlay.selftestGIF()
        for _ in 0..<100 where card.noticeURL == nil && card.notice != "Không tạo được GIF" {
            try? await Task.sleep(for: .milliseconds(100))
        }
        selftest("record selftest: trạng thái thẻ \(card.notice ?? "-")")
        try? await Task.sleep(for: .seconds(1.5))
        overlay.selftestHover(false)
        guard let url = card.noticeURL, let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let first = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        selftest("record selftest: GIF \(CGImageSourceGetCount(src)) khung, \(first.width)x\(first.height), \(bytes / 1024) KB")
        return url
    }

    /// Mở cửa sổ cắt cho thẻ trên cùng, xuất GIF rồi MP4 đoạn 0,5–2,5 giây. Trả về các file đã tạo.
    private static func checkTrim(_ overlay: QuickOverlayController,
                                  open: (CardModel) -> TrimWindowController?) async -> [URL] {
        for _ in 0..<50 where overlay.selftestTop?.video == nil { try? await Task.sleep(for: .milliseconds(100)) }
        guard let card = overlay.selftestTop, let window = open(card) else {
            selftest("trim selftest: LỖI không mở được cửa sổ cắt")
            return []
        }
        try? await Task.sleep(for: .seconds(2))
        selftest("trim selftest: cửa sổ mở")
        var made: [URL] = []
        let name = card.video!.url.deletingPathExtension().lastPathComponent
        for gif in [true, false] {
            window.selftestExport(range: 0.5...2.5, gif: gif)
            while window.selftestBusy { try? await Task.sleep(for: .milliseconds(100)) }
            let folder = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Screenshots").resolvingSymlinksInPath()
            let url = folder.appendingPathComponent(gif ? "\(name) (cắt).gif" : "\(name) (cắt).mp4")
            guard FileManager.default.fileExists(atPath: url.path) else {
                selftest("trim selftest: LỖI không thấy \(url.lastPathComponent)")
                continue
            }
            made.append(url)
            if gif, let src = CGImageSourceCreateWithURL(url as CFURL, nil), let first = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                selftest("trim selftest: GIF \(CGImageSourceGetCount(src)) khung, \(first.width)x\(first.height)")
            } else {
                selftest("trim selftest: MP4 \(String(format: "%.2f", await VideoExporter.duration(of: url))) s")
            }
            try? await Task.sleep(for: .seconds(1))
        }
        selftest("trim selftest: thẻ trỏ tới \(card.video?.url.lastPathComponent ?? "-")")
        window.close()
        return made
    }

    private static func sampleWindow(_ frame: CGRect) -> NSWindow {
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Nổi trên cả hộp thoại của app khác để không quay nhầm cửa sổ người dùng đang mở
        // (vẫn dưới vòng bấm, ở mức statusBar + 1).
        window.level = .statusBar
        let content = NSView(frame: CGRect(origin: .zero, size: frame.size))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.systemBlue.cgColor
        let square = NSView(frame: CGRect(x: 0, y: 130, width: 100, height: 100))
        square.wantsLayer = true
        square.layer?.backgroundColor = NSColor.systemYellow.cgColor
        content.addSubview(square)
        window.contentView = content
        window.orderFrontRegardless()
        var x: CGFloat = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { _ in
            MainActor.assumeIsolated {
                x = (x + 12).truncatingRemainder(dividingBy: frame.width - 100)
                square.frame.origin.x = x
            }
        }
        sample = window
        return window
    }

    /// Ghi thời lượng, kích thước, codec, số khung; và tỉ lệ điểm ảnh đỏ (vòng bấm) ngay sau mỗi cú bấm.
    private static func inspect(_ url: URL, ripples: [Double]) async {
        let asset = AVURLAsset(url: url)
        do {
            let duration = try await asset.load(.duration).seconds
            var info = "\(url.path) — \(String(format: "%.2f", duration)) s"
            if let track = try await asset.loadTracks(withMediaType: .video).first {
                let size = try await track.load(.naturalSize)
                let rate = try await track.load(.nominalFrameRate)
                info += ", \(Int(size.width))x\(Int(size.height)), \(String(format: "%.1f", rate)) fps"
            }
            selftest("record selftest: \(info)")
        } catch {
            selftest("record selftest: LỖI đọc file \(error)")
        }
        // Mốc giờ của cú bấm lệch với đầu video vài trăm ms: quét quanh mỗi cú bấm, lấy khung đỏ nhất.
        selftest("record selftest: trước bấm \(await maxRed(asset, [0.3, 0.5, 0.7])) điểm đỏ")
        for (i, r) in ripples.enumerated() {
            let red = await maxRed(asset, stride(from: r - 0.2, through: r + 0.6, by: 0.1).map { $0 })
            selftest("record selftest: bấm \(i + 1) (\(String(format: "%.2f", r)) s) \(red) điểm đỏ")
        }
    }

    nonisolated private static func maxRed(_ asset: AVAsset, _ times: [Double]) async -> Int {
        let gen = AVAssetImageGenerator(asset: asset)
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        var best = 0
        for t in times {
            guard let (image, _) = try? await gen.image(at: CMTime(seconds: t, preferredTimescale: 600)) else { continue }
            best = max(best, redPixels(image))
        }
        return best
    }

    nonisolated private static func redPixels(_ image: CGImage) -> Int {
        let w = image.width, h = image.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var red = 0
        for i in stride(from: 0, to: w * h * 4, by: 4) where Int(px[i]) > Int(px[i + 1]) + 50 && px[i] > px[i + 2] { red += 1 }
        return red
    }
}
#endif
