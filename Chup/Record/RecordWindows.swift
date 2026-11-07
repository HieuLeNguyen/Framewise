import AppKit
import QuartzCore
import SwiftUI

/// Đếm ngược 3‑2‑1 ở giữa vùng quay. Esc thì huỷ.
@MainActor
final class CountdownWindow {
    @Observable final class Model { var number = 3 }

    private let panel: KeyPanel
    private let model = Model()
    private var cancelled = false

    init(centeredIn frame: CGRect) {
        let size: CGFloat = 160
        panel = KeyPanel(contentRect: CGRect(x: frame.midX - size / 2, y: frame.midY - size / 2, width: size, height: size),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: CountdownView(model: model))
        panel.onEscape = { [weak self] in self?.cancel() }
    }

    /// `false` khi bị huỷ.
    func run() async -> Bool {
        panel.makeKeyAndOrderFront(nil)
        defer { panel.orderOut(nil) }
        for n in stride(from: 3, through: 1, by: -1) {
            model.number = n
            selftest("record: đếm \(n)")
            try? await Task.sleep(for: .seconds(1))
            if cancelled { return false }
        }
        return true
    }

    func cancel() { cancelled = true }
}

private struct CountdownView: View {
    let model: CountdownWindow.Model

    var body: some View {
        Text("\(model.number)")
            .font(.system(size: 96, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText(countsDown: true))
            .animation(.snappy, value: model.number)
            .frame(width: 150, height: 150)
            .background(.regularMaterial, in: Circle())
            .overlay(Circle().strokeBorder(.separator, lineWidth: 0.5))
            .frame(width: 160, height: 160)
    }
}

/// Panel nhận phím khi không kích hoạt app (Esc).
final class KeyPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53 { onEscape?(); return }
        super.sendEvent(event)
    }
}

/// Viền đỏ 2 điểm nằm ngay ngoài vùng quay (không lọt vào video), bỏ qua chuột.
@MainActor
final class RecordingFrameWindow {
    private let panel: NSPanel

    init(around frame: CGRect) {
        panel = NSPanel(contentRect: frame.insetBy(dx: -3, dy: -3), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        let view = NSView()
        view.wantsLayer = true
        view.layer?.borderColor = NSColor.systemRed.cgColor
        view.layer?.borderWidth = 2
        view.layer?.cornerRadius = 2
        panel.contentView = view
    }

    func show() { panel.orderFrontRegardless() }
    func close() { panel.orderOut(nil) }
}

/// Lớp trong suốt phủ màn hình đang quay; vẽ vòng đỏ mờ dần tại mỗi cú bấm chuột.
/// Cửa sổ này được giữ lại trong video. Nghe cú bấm bằng monitor toàn cục, không cần quyền Trợ năng.
@MainActor
final class ClickRippleWindow {
    private let panel: NSPanel
    private var monitors: [Any] = []

    init(screenFrame: CGRect) {
        panel = NSPanel(contentRect: screenFrame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
    }

    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }

    func show() {
        panel.orderFrontRegardless()
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.ripple(at: NSEvent.mouseLocation) }
        }) { monitors.append(m) }
        // Cú bấm vào cửa sổ của chính Framewise (thẻ, thanh menu) không tới monitor toàn cục.
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.ripple(at: NSEvent.mouseLocation)
            return event
        }) { monitors.append(m) }
    }

    func close() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        panel.orderOut(nil)
    }

    /// `point`: toạ độ Cocoa toàn cục.
    func ripple(at point: CGPoint) {
        guard let layer = panel.contentView?.layer, panel.frame.contains(point) else { return }
        let d: CGFloat = 36
        let local = CGPoint(x: point.x - panel.frame.minX, y: point.y - panel.frame.minY)
        let ring = CAShapeLayer()
        ring.frame = CGRect(x: local.x - d / 2, y: local.y - d / 2, width: d, height: d)
        ring.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: d, height: d).insetBy(dx: 1.5, dy: 1.5), transform: nil)
        ring.fillColor = NSColor.systemRed.withAlphaComponent(0.3).cgColor
        ring.strokeColor = NSColor.systemRed.cgColor
        ring.lineWidth = 3
        ring.opacity = 0
        layer.addSublayer(ring)

        // Nở nhanh, giữ đậm nửa đầu rồi mới mờ, để video 30 fps vẫn bắt được vài khung rõ.
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.6
        scale.toValue = 1.1
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.5, 1]
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 0.45
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        ring.add(group, forKey: "ripple")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { ring.removeFromSuperlayer() }
    }
}
