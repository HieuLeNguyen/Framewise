import AppKit
import AVKit
import ChupCore

/// Cửa sổ xem lại một clip: trình phát và thanh cắt kiểu QuickTime (hai đầu vàng), rồi Lưu MP4 / Lưu GIF.
/// File gốc không bao giờ bị ghi đè.
@MainActor
final class TrimWindowController: NSWindowController, NSWindowDelegate {
    /// Đã lưu MP4 đã cắt: thẻ trỏ tới file mới.
    var onSavedMP4: ((VideoClip) -> Void)?
    var onClose: (() -> Void)?

    private let clip: VideoClip
    private let videos: VideoOutput
    private let player: AVPlayer
    private let playerView = AVPlayerView()
    private let status = NSTextField(labelWithString: "")
    private let progress = NSProgressIndicator()
    private let retrimButton = NSButton(title: "Cắt lại", target: nil, action: nil)
    private let mp4Button = NSButton(title: "Lưu MP4", target: nil, action: nil)
    private let gifButton = NSButton(title: "Lưu GIF", target: nil, action: nil)
    private let closeButton = NSButton(title: "Đóng", target: nil, action: nil)
    private let revealButton = NSButton(title: "Hiện trong Finder", target: nil, action: nil)
    /// Đoạn đã chọn; `nil` là cả clip.
    private var range: ClosedRange<Double>?
    private var isTrimming = false
    private var export: Task<Void, Never>?
    private var savedURL: URL?

    init(clip: VideoClip, videos: VideoOutput) {
        self.clip = clip
        self.videos = videos
        player = AVPlayer(url: clip.url)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 720, height: 480),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.title = clip.url.lastPathComponent
        window.minSize = CGSize(width: 480, height: 320)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        buildContent()
        window.center()
    }

    required init?(coder: NSCoder) { fatalError() }

    func present() {
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        if !isTrimming, export == nil, savedURL == nil, range == nil { Task { await trim() } }
    }

    private func buildContent() {
        playerView.player = player
        playerView.controlsStyle = .inline
        playerView.translatesAutoresizingMaskIntoConstraints = false

        for (button, action) in [(retrimButton, #selector(retrimClicked)), (mp4Button, #selector(mp4Clicked)),
                                 (gifButton, #selector(gifClicked)), (closeButton, #selector(closeClicked)),
                                 (revealButton, #selector(revealClicked))] {
            button.target = self
            button.action = action
            button.bezelStyle = .push
        }
        // Không gán Return/Esc: thanh cắt của AVKit đã dùng hai phím này để xác nhận/bỏ.
        revealButton.isHidden = true
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        progress.style = .bar
        progress.isIndeterminate = false
        progress.minValue = 0
        progress.maxValue = 1
        progress.isHidden = true
        progress.widthAnchor.constraint(equalToConstant: 120).isActive = true

        let bar = NSStackView(views: [status, progress, revealButton, NSView(), retrimButton, gifButton, mp4Button, closeButton])
        bar.orientation = .horizontal
        bar.spacing = 8
        bar.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 12, right: 14)
        bar.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(playerView)
        content.addSubview(bar)
        NSLayoutConstraint.activate([
            playerView.topAnchor.constraint(equalTo: content.topAnchor),
            playerView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            playerView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            playerView.bottomAnchor.constraint(equalTo: bar.topAnchor),
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        window?.contentView = content
        update()
    }

    // MARK: - Cắt

    /// Bật thanh cắt; chờ người dùng xác nhận hoặc bỏ trên chính thanh đó.
    private func trim() async {
        // Thanh cắt chỉ bật được khi trình phát đã sẵn sàng.
        for _ in 0..<50 where !playerView.canBeginTrimming { try? await Task.sleep(for: .milliseconds(100)) }
        guard playerView.canBeginTrimming else { return }
        isTrimming = true
        update()
        let result = await playerView.beginTrimming()
        isTrimming = false
        if result == .okButton, let item = player.currentItem {
            let start = item.reversePlaybackEndTime.isNumeric ? item.reversePlaybackEndTime.seconds : 0
            let end = item.forwardPlaybackEndTime.isNumeric ? item.forwardPlaybackEndTime.seconds : clip.duration
            range = (end - start) < clip.duration - 0.05 ? max(0, start)...min(clip.duration, end) : nil
        }
        update()
    }

    @objc private func retrimClicked() { Task { await trim() } }

    // MARK: - Xuất

    @objc private func mp4Clicked() {
        guard let range else { return }
        run("Đang lưu MP4") { [videos, clip] progress in
            let url = try await videos.saveTrimmedMP4(of: clip.url, range: range, progress: progress)
            let duration = await VideoExporter.duration(of: url)
            return (url, "Đã lưu MP4", VideoClip(url: url, duration: duration, isSaved: true))
        }
    }

    @objc private func gifClicked() {
        guard Self.confirm(duration: range.map { $0.upperBound - $0.lowerBound } ?? clip.duration) else { return }
        run("Đang tạo GIF") { [videos, clip, range] progress in
            let (url, frames) = try await videos.saveGIF(of: clip.url, range: range, progress: progress)
            selftest("trim: GIF \(frames) khung → \(url.lastPathComponent)")
            return (url, "Đã lưu GIF", nil)
        }
    }

    /// Chạy một lượt xuất, hiện tiến trình; `body` trả file đã ghi, dòng báo và clip mới (nếu là MP4).
    private func run(_ label: String,
                     _ body: @escaping (@escaping @Sendable (Double) -> Void) async throws -> (URL, String, VideoClip?)) {
        guard export == nil else { return }
        status.stringValue = label + "…"
        progress.doubleValue = 0
        progress.isHidden = false
        revealButton.isHidden = true
        export = Task {
            let bar = progress
            do {
                let (url, message, newClip) = try await body { p in Task { @MainActor in bar.doubleValue = p } }
                savedURL = url
                status.stringValue = message
                status.toolTip = url.lastPathComponent
                revealButton.isHidden = false
                selftest("trim: \(message) → \(url.lastPathComponent)")
                if let newClip { onSavedMP4?(newClip) }
            } catch is CancellationError {
                status.stringValue = "Đã huỷ"
            } catch {
                status.stringValue = "Không lưu được: \(error.localizedDescription)"
                selftest("trim: lỗi \(error)")
            }
            progress.isHidden = true
            export = nil
            update()
        }
        update()
    }

    @objc private func revealClicked() {
        guard let savedURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([savedURL])
    }

    @objc private func closeClicked() { window?.performClose(nil) }

    func windowWillClose(_ notification: Notification) {
        export?.cancel()
        player.pause()
        onClose?()
    }

    // MARK: - Trạng thái nút

    private func update() {
        let busy = export != nil
        retrimButton.isEnabled = !isTrimming && !busy
        gifButton.isEnabled = !isTrimming && !busy
        mp4Button.isEnabled = !isTrimming && !busy && range != nil
        mp4Button.toolTip = range == nil ? "Chọn đoạn trên thanh cắt trước" : nil
        guard !busy, revealButton.isHidden else { return }
        if isTrimming {
            status.stringValue = "Kéo hai đầu vàng để chọn đoạn, rồi bấm Cắt ngắn"
        } else if let range {
            status.stringValue = "Đoạn \(DurationFormat.string(range.lowerBound)) – \(DurationFormat.string(range.upperBound)) "
                + "(\(String(format: "%.1f", range.upperBound - range.lowerBound)) giây)"
        } else {
            status.stringValue = "Cả clip (\(DurationFormat.string(clip.duration)))"
        }
    }

    private static func confirm(duration: Double) -> Bool {
        QuickOverlayController.confirmLongGIF(duration)
    }

    #if DEBUG
    /// Tự kiểm thử: đặt khoảng như khi kéo hai đầu vàng rồi xác nhận, và xuất.
    func selftestExport(range: ClosedRange<Double>, gif: Bool) {
        self.range = range
        isTrimming = false
        update()
        gif ? gifClicked() : mp4Clicked()
    }

    var selftestBusy: Bool { export != nil }
    #endif
}
