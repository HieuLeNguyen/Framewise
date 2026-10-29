#if DEBUG
import AppKit
import ChupCore
import NaturalLanguage
import Translation

/// CHUP_SELFTEST=translate-probe: nhận chữ + dịch một ảnh mẫu tiếng Anh trong sandbox thật,
/// ghi kết quả vào tmp của container và NSLog.
@MainActor
enum TranslateProbe {
    private static var window: NSWindow?
    private static var host: TranslationHost?

    static func run() async {
        var log = [String]()
        func note(_ s: String) { log.append(s); selftest("[translate-probe] " + s) }

        let host = TranslationHost()
        let window = NSWindow(contentRect: CGRect(x: 200, y: 400, width: 360, height: 80),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Kiểm tra dịch"
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(host.view)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        self.window = window
        self.host = host

        note("bắt đầu")
        guard let image = sampleImage() else { return note("không dựng được ảnh mẫu") }
        do {
            let lines = try await TextRecognizer.recognize(image)
            note("nhận chữ: \(lines.count) dòng")
            for l in lines { note("  \(l.text) @ \(l.rect.integral) \(String(format: "%.2f", l.confidence))") }
            let all = lines.map(\.text).joined(separator: "\n")
            let recognizer = NLLanguageRecognizer()
            recognizer.processString(all)
            let lang = recognizer.dominantLanguage
            note("ngôn ngữ: \(lang?.rawValue ?? "?")")
            let source = lang.map { Locale.Language(identifier: $0.rawValue) }
            let target = Locale.Language(identifier: "vi")
            if let source { note("trạng thái: \(await LanguageAvailability().status(from: source, to: target))") }
            note("đang dịch…")
            let out = try await host.translate(lines.map(\.text), from: source, to: target)
            for (a, b) in zip(lines, out) { note("  \(a.text) → \(b ?? "∅")") }
            note("XONG")
        } catch {
            note("LỖI: \(error)")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("translate-probe.txt")
        try? log.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        NSLog("[translate-probe] ghi %@", url.path)
    }

    private static func sampleImage() -> CGImage? {
        let w = 1400, h = 600
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let rows: [(String, CGFloat, CGFloat)] = [
            ("Unsaved changes", 64, 480),
            ("Do you want to save the changes you made", 40, 360),
            ("before closing this window?", 40, 305),
            ("Cancel", 40, 120),
        ]
        for (text, size, y) in rows {
            ctx.textPosition = CGPoint(x: 80, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(TextLayout.attributed(text, fontSize: size, color: CGColor(gray: 0, alpha: 1))), ctx)
        }
        return ctx.makeImage()
    }
}
#endif
