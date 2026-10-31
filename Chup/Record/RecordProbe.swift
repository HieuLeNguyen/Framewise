#if DEBUG
import AppKit
import AVFoundation

/// Kiểm tra rủi ro quay video trong sandbox (CHUP_SELFTEST=record-probe). Ghi kết quả vào selftest.log.
/// 1. Vùng cửa sổ mẫu có hoạt ảnh, 30 fps; cửa sổ mẫu được giữ lại, một ô đỏ của Chụp phải bị loại.
/// 2. Cả màn hình chính, 60 fps.  3. Bật âm thanh hệ thống.  4. Chuyển file vào thư mục lưu.
/// 5. CHUP_SELFTEST_PASTE=1: đưa URL file vào clipboard.
@MainActor
enum RecordProbe {
    private static var windows: [NSWindow] = []

    static func run(folders: FolderAccess) async {
        selftest("probe: bắt đầu")
        guard let screen = NSScreen.screens.first, let id = screen.displayID else { return }
        let engine = CaptureEngine()
        let recorder = ScreenRecorder()
        recorder.onFailure = { selftest("probe: luồng dừng lỗi \($0)") }

        // Cửa sổ mẫu: nền xanh, ô vàng chạy ngang 30 lần/giây.
        let size = CGSize(width: 640, height: 360)
        let frame = CGRect(x: screen.visibleFrame.minX + 100, y: screen.visibleFrame.maxY - size.height - 100,
                           width: size.width, height: size.height)
        let sample = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        sample.isReleasedWhenClosed = false
        let square = NSView(frame: CGRect(x: 0, y: 130, width: 100, height: 100))
        square.wantsLayer = true
        square.layer?.backgroundColor = NSColor.systemYellow.cgColor
        let content = NSView(frame: CGRect(origin: .zero, size: size))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.systemBlue.cgColor
        content.addSubview(square)
        sample.contentView = content
        sample.orderFrontRegardless()
        // Ô đỏ của Chụp đè góc trên-trái: không được lọt vào video.
        let cover = NSPanel(contentRect: CGRect(x: frame.minX, y: frame.maxY - 120, width: 160, height: 120),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        cover.isReleasedWhenClosed = false
        cover.backgroundColor = .systemRed
        cover.level = .floating
        cover.orderFrontRegardless()
        windows = [sample, cover]
        var x: CGFloat = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { _ in
            MainActor.assumeIsolated {
                x = (x + 12).truncatingRemainder(dividingBy: size.width - 100)
                square.frame.origin.x = x
            }
        }
        try? await Task.sleep(for: .milliseconds(500))

        let local = CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY,
                           width: frame.width, height: frame.height)
        var saved: URL?

        // 1. Vùng, 30 fps.
        if let url = await record(recorder, engine, id, rect: local, fps: 30, audio: false,
                                  keep: [CGWindowID(sample.windowNumber)], seconds: 3, label: "1 vùng 30fps") {
            await inspect(url, label: "1")
            await checkPixels(url)
            saved = url
        }
        // 2. Cả màn hình, 60 fps.
        if let url = await record(recorder, engine, id, rect: nil, fps: 60, audio: false,
                                  keep: [], seconds: 3, label: "2 màn hình 60fps") {
            await inspect(url, label: "2")
            try? FileManager.default.removeItem(at: url)
        }
        // 3. Âm thanh hệ thống.
        if let url = await record(recorder, engine, id, rect: local, fps: 30, audio: true,
                                  keep: [CGWindowID(sample.windowNumber)], seconds: 2, label: "3 âm thanh") {
            await inspect(url, label: "3")
            try? FileManager.default.removeItem(at: url)
        }
        timer.invalidate()
        windows.forEach { $0.orderOut(nil) }

        // 4. Chuyển vào thư mục lưu.
        if let url = saved {
            do {
                let dest = try await folders.withAccess { folder in
                    let dest = folder.appendingPathComponent("Quay thử nghiệm.mp4")
                    try? FileManager.default.removeItem(at: dest)
                    try FileManager.default.moveItem(at: url, to: dest)
                    return dest
                }
                selftest("probe 4: đã chuyển → \(dest.path)")
                saved = dest
            } catch {
                selftest("probe 4: LỖI chuyển file \(error)")
            }
        }
        // 5. Clipboard (chỉ khi được bật, vì ghi đè clipboard của người dùng).
        if ProcessInfo.processInfo.environment["CHUP_SELFTEST_PASTE"] == "1", let url = saved {
            NSPasteboard.general.clearContents()
            let ok = NSPasteboard.general.writeObjects([url as NSURL])
            selftest("probe 5: clipboard \(ok) types=\(NSPasteboard.general.types?.map(\.rawValue) ?? [])")
        }
        selftest("probe: xong")
    }

    private static func record(_ recorder: ScreenRecorder, _ engine: CaptureEngine, _ id: CGDirectDisplayID,
                               rect: CGRect?, fps: Int, audio: Bool, keep: Set<CGWindowID>,
                               seconds: Double, label: String) async -> URL? {
        do {
            let t0 = Date()
            _ = try await recorder.start(display: id, rect: rect, fps: fps, audio: audio, keep: keep, engine: engine)
            selftest("probe \(label): bắt đầu sau \(Int(Date().timeIntervalSince(t0) * 1000)) ms")
            try? await Task.sleep(for: .seconds(seconds))
            let t1 = Date()
            let url = try await recorder.stop()
            selftest("probe \(label): dừng sau \(Int(Date().timeIntervalSince(t1) * 1000)) ms → \(url.lastPathComponent)")
            return url
        } catch {
            selftest("probe \(label): LỖI \(error)")
            return nil
        }
    }

    private static func inspect(_ url: URL, label: String) async {
        let asset = AVURLAsset(url: url)
        do {
            let duration = try await asset.load(.duration).seconds
            let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            var info = "thời lượng \(String(format: "%.2f", duration)) s, \(bytes / 1024) KB"
            if let track = try await asset.loadTracks(withMediaType: .video).first {
                let size = try await track.load(.naturalSize)
                let rate = try await track.load(.nominalFrameRate)
                let formats = try await track.load(.formatDescriptions)
                let codec = formats.first.map { CMFormatDescriptionGetMediaSubType($0) }.map(fourCC) ?? "?"
                info += ", \(Int(size.width))x\(Int(size.height)), \(codec), \(String(format: "%.1f", rate)) fps, \(frameCount(asset, track)) khung"
            }
            let audio = try await asset.loadTracks(withMediaType: .audio)
            info += ", track âm thanh: \(audio.count)"
            selftest("probe \(label): \(info)")
        } catch {
            selftest("probe \(label): LỖI đọc file \(error)")
        }
    }

    private static func frameCount(_ asset: AVAsset, _ track: AVAssetTrack) -> Int {
        guard let reader = try? AVAssetReader(asset: asset) else { return -1 }
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(out)
        reader.startReading()
        var n = 0
        while let buf = out.copyNextSampleBuffer() { if CMSampleBufferGetNumSamples(buf) > 0 { n += 1 } }
        return n
    }

    /// Khung giữa video: phải thấy nền xanh của cửa sổ mẫu và không thấy ô đỏ.
    private static func checkPixels(_ url: URL) async {
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        guard let (image, _) = try? await gen.image(at: CMTime(seconds: 1.5, preferredTimescale: 600)) else {
            selftest("probe 1: LỖI lấy khung")
            return
        }
        let w = image.width, h = image.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var blue = 0, red = 0, yellow = 0, total = 0
        for i in stride(from: 0, to: w * h * 4, by: 4 * 7) {
            let (r, g, b) = (px[i], px[i + 1], px[i + 2])
            total += 1
            if b > 180 && r < 80 { blue += 1 }
            if r > 180 && g < 90 && b < 90 { red += 1 }
            if r > 180 && g > 150 && b < 130 { yellow += 1 }
        }
        selftest("probe 1: điểm ảnh xanh \(blue * 100 / total)%, vàng \(yellow * 100 / total)%, đỏ \(red * 100 / total)%")
    }

    private static func fourCC(_ code: FourCharCode) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8((code >> $0) & 0xff) }, encoding: .ascii) ?? "\(code)"
    }
}
#endif
