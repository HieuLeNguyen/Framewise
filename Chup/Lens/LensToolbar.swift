import AppKit
import SwiftUI

/// Hành động của thanh công cụ khung dịch.
struct LensActions {
    var copy: () -> Void
    var copyOriginal: () -> Void
    var togglePin: () -> Void
    var openLanguagePacks: () -> Void
}

/// Panel chứa thanh công cụ; bấm được kể cả khi khung đang ghim (khung bỏ qua chuột).
final class LensToolbarPanel: NSPanel {
    let hosting: NSHostingView<LensToolbarView>

    init(model: LensModel, actions: LensActions) {
        hosting = NSHostingView(rootView: LensToolbarView(model: model, actions: actions))
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        contentView = hosting
    }

    override var canBecomeKey: Bool { false }

    var fittingSize: CGSize { hosting.fittingSize }
}

struct LensToolbarView: View {
    let model: LensModel
    let actions: LensActions

    var body: some View {
        HStack(spacing: 2) {
            content
            if let pair = model.pairName, model.phase == .shown, model.message == nil {
                Text(pair)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 6)
                    .padding(.trailing, 4)
            }
        }
        .font(.system(size: 12))
        .padding(4)
        .fixedSize()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator, lineWidth: 0.5))
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .recognizing, .translating:
            ProgressView().controlSize(.small).padding(.horizontal, 4)
            Text(model.phase == .recognizing ? "Đang nhận chữ…" : "Đang dịch…")
                .foregroundStyle(.secondary)
                .padding(.trailing, 4)
            if model.pinned { button("pin.slash", "Bỏ ghim", action: actions.togglePin) }
        case .shown:
            if let message = model.message {
                Text(message).padding(.horizontal, 6)
                if model.needsLanguagePack { button(nil, "Quản lý gói…", action: actions.openLanguagePacks) }
            }
            if model.pinned {
                // Khung ghim: luôn bỏ ghim được, kể cả lúc chữ đang đổi (chưa có khối).
                button("pin.slash", "Bỏ ghim", action: actions.togglePin)
                if !model.blocks.isEmpty { button(nil, model.copied == "copy" ? "Đã copy" : "Copy", action: actions.copy) }
            } else if !model.blocks.isEmpty {
                button(nil, model.copied == "copy" ? "Đã copy" : (model.hasSelection ? "Copy bản dịch" : "Copy"), action: actions.copy)
                button(nil, model.copied == "original" ? "Đã copy" : "Copy gốc", action: actions.copyOriginal)
                button("pin", "Ghim", action: actions.togglePin)
            }
        }
    }

    /// Nút chữ (khi `symbol == nil`) hoặc nút có biểu tượng.
    private func button(_ symbol: String?, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let symbol {
                    SwiftUI.Label(title, systemImage: symbol)
                } else {
                    Text(title)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(title)
    }
}

/// Nút đóng tròn ở góc trên-phải của khung, panel riêng nên vẫn bấm được khi khung ghim bỏ qua chuột.
final class LensCloseButtonPanel: NSPanel {
    static let size: CGFloat = 22

    init(action: @escaping () -> Void) {
        super.init(contentRect: CGRect(x: 0, y: 0, width: Self.size, height: Self.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        contentView = NSHostingView(rootView: LensCloseButton(action: action))
    }

    override var canBecomeKey: Bool { false }

    /// Tâm nút nằm đúng góc trên-phải của `frame`, kẹp trong màn hình.
    func place(at frame: CGRect) {
        let visible = NSScreen.screens.first { $0.frame.intersects(frame) }?.frame ?? frame
        let half = Self.size / 2
        let x = min(max(frame.maxX - half, visible.minX), visible.maxX - Self.size)
        let y = min(max(frame.maxY - half, visible.minY), visible.maxY - Self.size)
        setFrameOrigin(CGPoint(x: x, y: y))
    }
}

private struct LensCloseButton: View {
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(hover ? .primary : .secondary)
                .frame(width: LensCloseButtonPanel.size, height: LensCloseButtonPanel.size)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.separator, lineWidth: 0.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Đóng (Esc)")
        .accessibilityLabel("Đóng")
    }
}
