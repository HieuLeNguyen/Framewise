#if DEBUG
import AppKit
import ChupCore

/// Tự kiểm thử dịch trực tiếp: cửa sổ mẫu chữ tiếng Anh, rồi mở khung dịch trên đúng vùng của nó (không cần kéo).
@MainActor
enum LensSelftest {
    private static var sample: NSWindow?

    static func run(_ lens: LensController) async {
        let env = ProcessInfo.processInfo.environment
        // CHUP_SELFTEST_APPEARANCE=light|dark: ép giao diện để chụp thanh công cụ ở cả hai.
        switch env["CHUP_SELFTEST_APPEARANCE"] {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        guard let screen = NSScreen.screens.first else { return }
        let size = CGSize(width: 720, height: 420)
        let frame = CGRect(x: screen.visibleFrame.minX + 120, y: screen.visibleFrame.maxY - size.height - 120,
                           width: size.width, height: size.height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let imageView = NSImageView(frame: CGRect(origin: .zero, size: size))
        imageView.imageScaling = .scaleAxesIndependently
        let sample = sampleImage(size, scale: screen.backingScaleFactor, appearance: env["CHUP_SELFTEST_LENS_BG"])
        imageView.image = NSImage(cgImage: sample, size: size)
        window.contentView = imageView
        window.orderFrontRegardless()
        self.sample = window
        try? await Task.sleep(for: .milliseconds(400))

        guard let id = screen.displayID else { return }
        let target = DisplayTarget(displayID: id, frame: screen.frame, scale: screen.backingScaleFactor, frozenImage: nil)
        let local = CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
        let pixelRect = CGRect(x: local.minX * target.scale, y: local.minY * target.scale,
                               width: local.width * target.scale, height: local.height * target.scale)
        // CHUP_SELFTEST_PREPARE=1: nạp sẵn như khi nhấn ⌘⇧2, chờ như thời gian kéo chọn.
        if env["CHUP_SELFTEST_PREPARE"] == "1" {
            lens.prepare()
            try? await Task.sleep(for: .seconds(1.2))
        }
        // Chụp loại trừ mọi cửa sổ của Framewise (kể cả cửa sổ mẫu), nên đưa thẳng ảnh mẫu vào.
        lens.open(RegionCapture(target: target, pixelRect: pixelRect, image: sample))

        // CHUP_SELFTEST_LENS=hover|select|option: đặt trạng thái sau khi dịch xong.
        guard let mode = env["CHUP_SELFTEST_LENS"] else { return }
        while lens.model?.phase != .shown { try? await Task.sleep(for: .milliseconds(100)) }
        guard let model = lens.model else { return }
        switch mode {
        case "hover": model.hovered = 1
        case "select": model.selection.begin(2); model.selection.extend(to: 3)
        case "option": model.showOriginal = true
        case "pin":
            // Cửa sổ mẫu phải chụp được như của app khác; sau 2 giây đổi sang ảnh có chữ khác.
            CaptureEngine.selftestVisibleWindows = [CGWindowID(window.windowNumber)]
            lens.togglePin()
            try? await Task.sleep(for: .seconds(2))
            selftest("lens selftest: đổi chữ")
            imageView.image = NSImage(cgImage: sampleImage(size, scale: screen.backingScaleFactor, appearance: env["CHUP_SELFTEST_LENS_BG"], changed: true), size: size)
        default: break
        }
        selftest("lens selftest: \(mode)")
    }

    /// Tiêu đề, một đoạn ba dòng, một dòng ghi chú và hai nút; `appearance == "dark"` thì nền tối kiểu game.
    static func sampleImage(_ size: CGSize, scale: CGFloat, appearance: String?, changed: Bool = false) -> CGImage {
        let w = Int(size.width * scale), h = Int(size.height * scale)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        let dark = appearance == "dark"
        let bg = dark ? CGColor(srgbRed: 0.1, green: 0.13, blue: 0.19, alpha: 1) : CGColor(srgbRed: 0.98, green: 0.98, blue: 0.97, alpha: 1)
        let ink = CGColor(gray: dark ? 0.92 : 0.12, alpha: 1)
        ctx.setFillColor(bg); ctx.fill(CGRect(origin: .zero, size: size))
        func text(_ s: String, _ fs: CGFloat, _ x: CGFloat, _ yFromTop: CGFloat, color: CGColor? = nil) {
            ctx.textPosition = CGPoint(x: x, y: size.height - yFromTop)
            CTLineDraw(CTLineCreateWithAttributedString(TextLayout.attributed(s, fontSize: fs, color: color ?? ink)), ctx)
        }
        if appearance == "long" {
            // Trang tài liệu nhiều chữ: 4 đoạn × 4 dòng.
            let lines = [
                "Apple platforms offer powerful tools for building apps that look great",
                "and run fast. Swift is a modern language that is safe by design and",
                "lets you write expressive code. SwiftUI helps you build user interfaces",
                "across all Apple platforms with the power of Swift.",
            ]
            for p in 0..<4 { for (i, l) in lines.enumerated() { text(l, 15, 24, 40 + CGFloat(p) * 96 + CGFloat(i) * 20) } }
            return ctx.makeImage()!
        }
        text(changed ? "Graphics settings" : "Getting started with SwiftData", 30, 32, 60)
        text("SwiftData makes it easy to persist data using declarative", 17, 32, 120)
        text("code. You can query and filter data using regular Swift", 17, 32, 144)
        text("code, and it integrates seamlessly with SwiftUI.", 17, 32, 168)
        text(changed ? "Texture detail: Ultra" : "Shadow quality: High", 17, 32, 240)
        text("Vertical sync: Off", 17, 32, 270)
        ctx.setFillColor(CGColor(gray: dark ? 0.3 : 0.85, alpha: 1)); ctx.fill(CGRect(x: 32, y: 40, width: 130, height: 44))
        ctx.setFillColor(CGColor(srgbRed: 0.1, green: 0.45, blue: 0.85, alpha: 1)); ctx.fill(CGRect(x: 540, y: 40, width: 150, height: 44))
        text("Cancel", 17, 68, size.height - 68)
        text("Apply changes", 17, 556, size.height - 68, color: CGColor(gray: 1, alpha: 1))
        return ctx.makeImage()!
    }
}
#endif
