import AppKit
import ChupCore
import SwiftUI

/// Thanh công cụ ⌘⇧5: gom bốn kiểu chụp (cả chụp cuộn), hai kiểu quay và tuỳ chọn quay.
/// Panel không kích hoạt app nhưng nhận được Esc/Return; bấm ra ngoài thì đóng.
@MainActor
final class CaptureToolbar {
    /// Gọi sau khi thanh đã đóng.
    var onPick: ((ToolbarMode) -> Void)?

    private let prefs: Preferences
    private var panel: CaptureToolbarPanel?
    private var outsideMonitor: Any?

    init(prefs: Preferences) { self.prefs = prefs }

    var isShown: Bool { panel != nil }

    func toggle() { isShown ? close() : show() }

    func show() {
        guard panel == nil else { return }
        let model = ToolbarModel(prefs: prefs)
        let panel = CaptureToolbarPanel(model: model)
        panel.onPick = { [weak self] mode in self?.pick(mode) }
        panel.onClose = { [weak self] in self?.close() }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let size = panel.fittingSize
        if let visible = screen?.visibleFrame {
            panel.setFrame(CGRect(x: (visible.midX - size.width / 2).rounded(), y: visible.minY + 24,
                                  width: size.width, height: size.height), display: false)
        }
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func close() {
        if panel != nil { selftest("toolbar: đóng") }
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor) }
        outsideMonitor = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func pick(_ mode: ToolbarMode) {
        prefs.lastToolbarMode = mode
        selftest("toolbar: chọn \(mode.rawValue)")
        close()
        onPick?(mode)
    }
}

/// Trạng thái thanh; tuỳ chọn ghi thẳng vào `Preferences`.
@MainActor @Observable
final class ToolbarModel {
    @ObservationIgnored private let prefs: Preferences
    var selected: ToolbarMode
    var audio: Bool { didSet { prefs.recordAudio = audio } }
    var showClicks: Bool { didSet { prefs.recordShowClicks = showClicks } }
    var countdown: Bool { didSet { prefs.recordCountdown = countdown } }
    var fps: Int { didSet { prefs.recordFPS = fps } }

    init(prefs: Preferences) {
        self.prefs = prefs
        selected = prefs.lastToolbarMode
        audio = prefs.recordAudio
        showClicks = prefs.recordShowClicks
        countdown = prefs.recordCountdown
        fps = prefs.recordFPS
    }
}

final class CaptureToolbarPanel: NSPanel {
    var onPick: ((ToolbarMode) -> Void)?
    var onClose: (() -> Void)?
    private let model: ToolbarModel
    private var hosting: NSHostingView<CaptureToolbarView>!

    init(model: ToolbarModel) {
        self.model = model
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        hosting = NSHostingView(rootView: CaptureToolbarView(
            model: model,
            pick: { [weak self] in self?.onPick?($0) },
            close: { [weak self] in self?.onClose?() }))
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        contentView = hosting
    }

    override var canBecomeKey: Bool { true }

    var fittingSize: CGSize { hosting.fittingSize }

    /// Esc đóng, Return chạy nút đang tô, ←/→ đổi nút tô.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            switch event.keyCode {
            case 53: onClose?(); return
            case 36, 76: onPick?(model.selected); return
            case 123, 124:
                let all = ToolbarMode.allCases
                let i = all.firstIndex(of: model.selected) ?? 0
                model.selected = all[(i + (event.keyCode == 124 ? 1 : all.count - 1)) % all.count]
                return
            default: break
            }
        }
        super.sendEvent(event)
    }
}

struct CaptureToolbarView: View {
    @Bindable var model: ToolbarModel
    let pick: (ToolbarMode) -> Void
    let close: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            item(.region, "crop", "Vùng")
            item(.window, "macwindow", "Cửa sổ")
            item(.screen, "desktopcomputer", "Màn hình")
            item(.scroll, "rectangle.expand.vertical", "Cuộn")
            separator
            item(.recordRegion, "rectangle.dashed.badge.record", "Quay vùng")
            item(.recordScreen, "menubar.dock.rectangle.badge.record", "Quay màn hình")
            separator
            options
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("Đóng (Esc)")
        }
        .padding(6)
        .fixedSize()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator, lineWidth: 0.5))
    }

    private var separator: some View {
        Divider().frame(height: 36).padding(.horizontal, 4)
    }

    private func item(_ mode: ToolbarMode, _ symbol: String, _ title: String) -> some View {
        let selected = model.selected == mode
        return Button { pick(mode) } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 17))
                    .frame(height: 20)
                Text(title).font(.system(size: 11))
            }
            .frame(width: 86, height: 50)
            .foregroundStyle(selected ? Color.accentColor : .primary)
            .background(selected ? Color.accentColor.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(title)
    }

    private var options: some View {
        Menu {
            Section("Khi quay") {
                Toggle("Âm thanh hệ thống", isOn: $model.audio)
                Toggle("Hiện cú bấm chuột", isOn: $model.showClicks)
                Toggle("Đếm ngược 3 giây", isOn: $model.countdown)
            }
            Picker("Khung hình/giây", selection: $model.fps) {
                Text("30 khung hình/giây").tag(30)
                Text("60 khung hình/giây").tag(60)
            }
            .pickerStyle(.inline)
        } label: {
            Text("Tuỳ chọn").font(.system(size: 12))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 6)
    }
}
