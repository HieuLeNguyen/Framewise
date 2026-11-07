import AppKit
import QuartzCore
import SwiftUI

/// Viền nét đứt màu nhấn nằm ngay ngoài vùng chụp cuộn (không lọt vào ảnh), bỏ qua chuột.
@MainActor
final class ScrollBorderWindow {
    private let panel: NSPanel

    init(around frame: CGRect) {
        let outer = frame.insetBy(dx: -3, dy: -3)
        panel = NSPanel(contentRect: outer, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        let view = NSView()
        view.wantsLayer = true
        let dash = CAShapeLayer()
        dash.frame = CGRect(origin: .zero, size: outer.size)
        dash.path = CGPath(rect: CGRect(origin: .zero, size: outer.size).insetBy(dx: 1, dy: 1), transform: nil)
        dash.fillColor = nil
        dash.strokeColor = NSColor.controlAccentColor.cgColor
        dash.lineWidth = 2
        dash.lineDashPattern = [6, 4]
        view.layer?.addSublayer(dash)
        panel.contentView = view
    }

    func show() { panel.orderFrontRegardless() }
    func close() { panel.orderOut(nil) }
}

/// Trạng thái panel điều khiển chụp cuộn.
@MainActor @Observable
final class ScrollPanelModel {
    enum Status { case start, stitching, slowDown, lost, limit, saving }

    var status = Status.start
    var preview: CGImage?
    var pixelWidth = 0
    var pixelHeight = 0
    /// Chiều cao khung xem trước (điểm), cố định để panel không đổi cỡ.
    var previewHeight: CGFloat = 300

    var statusText: String {
        switch status {
        case .start: "Cuộn xuống để chụp"
        case .stitching: "Đang ghép…"
        case .slowDown: "Cuộn chậm lại"
        case .lost: "Cuộn lên lại chỗ cũ"
        case .limit: "Đã đạt chiều dài tối đa"
        case .saving: "Đang lưu…"
        }
    }

    var sizeText: String { "\(Self.grouped(pixelWidth)) × \(Self.grouped(pixelHeight)) px" }

    /// 8420 → "8 420".
    static func grouped(_ n: Int) -> String {
        let digits = Array(String(n))
        var out = ""
        for (i, d) in digits.enumerated() {
            if i > 0, (digits.count - i) % 3 == 0 { out.append(" ") }
            out.append(d)
        }
        return out
    }
}

/// Panel cạnh vùng: trạng thái, ảnh đang ghép thu nhỏ, kích thước, Xong / Huỷ.
/// Không kích hoạt app nhưng nhận phím khi đang là cửa sổ phím: Return là Xong, Esc là Huỷ.
final class ScrollControlPanel: NSPanel {
    static let width: CGFloat = 164

    var onDone: (() -> Void)?
    var onCancel: (() -> Void)?

    init(model: ScrollPanelModel) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let hosting = NSHostingView(rootView: ScrollPanelView(
            model: model,
            done: { [weak self] in self?.onDone?() },
            cancel: { [weak self] in self?.onCancel?() }))
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        contentView = hosting
        setContentSize(hosting.fittingSize)
    }

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            switch event.keyCode {
            case 53: onCancel?(); return
            case 36, 76: onDone?(); return
            default: break
            }
        }
        super.sendEvent(event)
    }

    /// Đặt bên phải vùng nếu đủ chỗ, không thì bên trái, không nữa thì trong góc dưới-phải của vùng
    /// (panel là cửa sổ của Framewise nên không lọt vào ảnh).
    func place(beside region: CGRect, in visible: CGRect) {
        let size = frame.size
        let gap: CGFloat = 12
        let top = min(region.maxY, visible.maxY) - size.height
        let y = max(visible.minY, top)
        let origin: CGPoint
        if region.maxX + gap + size.width <= visible.maxX {
            origin = CGPoint(x: region.maxX + gap, y: y)
        } else if region.minX - gap - size.width >= visible.minX {
            origin = CGPoint(x: region.minX - gap - size.width, y: y)
        } else {
            origin = CGPoint(x: region.maxX - size.width - gap, y: max(visible.minY, region.minY) + gap)
        }
        setFrameOrigin(origin)
    }

    #if DEBUG
    /// Ảnh của panel (tự kiểm thử).
    func snapshot() -> CGImage? {
        guard let view = contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.cgImage
    }
    #endif
}

private struct ScrollPanelView: View {
    let model: ScrollPanelModel
    let done: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.statusText)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(model.status == .slowDown || model.status == .lost ? Color.orange : .primary)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.15), value: model.status)
            preview
            Text(model.sizeText)
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button("Huỷ", action: cancel)
                    .help("Huỷ (Esc)")
                    .frame(maxWidth: .infinity)
                Button("Xong", action: done)
                    .buttonStyle(.borderedProminent)
                    .help("Xong (Return hoặc ⇧⌘5)")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.regular)
            .disabled(model.status == .saving || model.status == .limit)
        }
        .padding(12)
        .frame(width: ScrollControlPanel.width)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator, lineWidth: 0.5))
    }

    /// Ảnh xem trước căn đáy: luôn thấy phần mới nhất.
    private var preview: some View {
        let inner = ScrollControlPanel.width - 24
        return ZStack(alignment: .bottom) {
            Color.secondary.opacity(0.08)
            if let image = model.preview {
                let height = inner * CGFloat(image.height) / CGFloat(max(image.width, 1))
                Image(decorative: image, scale: 1)
                    .resizable()
                    .frame(width: inner, height: height)
            }
        }
        .frame(width: inner, height: model.previewHeight, alignment: .bottom)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator, lineWidth: 0.5))
    }
}
