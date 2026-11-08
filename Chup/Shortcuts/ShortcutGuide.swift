import AppKit
import ChupCore
import SwiftUI

/// Hướng dẫn tắt phím chụp màn hình mặc định của macOS để Framewise dùng được ⇧⌘3/4/5.
/// Framewise không tự đổi cài đặt hệ thống: chỉ mở đúng trang Bàn phím để người dùng tự bỏ chọn.
struct ShortcutGuideView: View {
    var onDone: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "keyboard").font(.system(size: 30)).foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Dùng ⇧⌘3, ⇧⌘4, ⇧⌘5 với Framewise").font(.title3.weight(.semibold))
                        Text("macOS đang giữ các phím này cho công cụ chụp có sẵn, nên Framewise không nhận được. Tắt chúng một lần là xong.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(SystemShortcuts.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(i + 1)").font(.caption.weight(.bold)).foregroundStyle(.white)
                            .frame(width: 18, height: 18).background(Circle().fill(Color.accentColor))
                        Text(step).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    Text("Bỏ chọn trong Ảnh màn hình").font(.caption).foregroundStyle(.secondary)
                    Text("Phím").font(.caption).foregroundStyle(.secondary)
                    Text("Framewise dùng để").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(SystemShortcuts.screenshot, id: \.self) { e in
                    GridRow {
                        Text(e.systemTitle).fixedSize(horizontal: false, vertical: true)
                        Text(e.keys).monospaced().fixedSize()
                        Text(e.framewiseUse ?? "—").fixedSize(horizontal: false, vertical: true).foregroundStyle(e.framewiseUse == nil ? .secondary : .primary)
                    }
                    .font(.callout)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
            Text("Muốn dùng lại công cụ chụp của macOS thì bật lại các ô này. ⇧⌘2 (dịch trên màn hình) không trùng phím nào nên dùng được ngay.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Mở Cài đặt Bàn phím") { NSWorkspace.shared.open(SystemShortcuts.keyboardSettingsURL) }
                    .keyboardShortcut(.defaultAction)
                if let onDone {
                    Spacer()
                    Button("Để sau", action: onDone)
                }
            }
        }
    }
}

/// Cửa sổ hướng dẫn: tự hiện ở lần chạy đầu, mở lại từ menu và từ Cài đặt.
@MainActor
final class ShortcutGuideWindowController: NSWindowController {
    init() {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Phím tắt Framewise"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.contentView = NSHostingView(rootView: ShortcutGuideView { [weak self] in self?.close() }
            .padding(20).frame(width: 600))
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("không dùng") }

    func show() {
        NSApp.activate()
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
    }
}
