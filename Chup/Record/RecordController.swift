import AppKit
import AVFoundation
import ChupCore

/// Một clip đã quay xong.
struct VideoClip {
    var url: URL
    var duration: Double
    /// Đã nằm trong thư mục lưu (không còn ở thư mục tạm).
    var isSaved: Bool
}

/// Điều phối một lượt quay: chọn vùng → đếm ngược → quay (viền đỏ, vòng bấm) → dừng → giao file.
@MainActor
final class RecordController {
    enum Kind { case region, screen }

    /// Vùng quay: màn hình, khung theo điểm gốc trên-trái màn hình (`nil` = cả màn hình), khung Cocoa toàn cục.
    struct Area {
        var displayID: CGDirectDisplayID
        var rect: CGRect?
        var cocoaFrame: CGRect
        var screenFrame: CGRect
    }

    private enum State { case idle, preparing, recording(Date), stopping }

    /// Báo thanh menu: giờ bắt đầu khi đang quay, `nil` khi thôi.
    var onRecordingChanged: ((Date?) -> Void)?
    /// Clip đã giao xong (kèm kết quả lưu file).
    var onFinished: ((VideoClip, OutputResult) -> Void)?

    private let coordinator: CaptureCoordinator
    private let prefs: Preferences
    private let output: VideoOutput
    private let engine = CaptureEngine()
    private let recorder = ScreenRecorder()
    private var state = State.idle
    private var countdown: CountdownWindow?
    private var frame: RecordingFrameWindow?
    private(set) var ripple: ClickRippleWindow?
    private var screenObserver: NSObjectProtocol?
    private var failure: Error?

    init(coordinator: CaptureCoordinator, prefs: Preferences, output: VideoOutput) {
        self.coordinator = coordinator
        self.prefs = prefs
        self.output = output
        recorder.onFailure = { [weak self] error in
            self?.failure = error
            Task { await self?.stop() }
        }
    }

    /// Đang chọn vùng, đếm ngược, quay hoặc đang dừng.
    var isActive: Bool { if case .idle = state { false } else { true } }
    var isRecording: Bool { if case .recording = state { true } else { false } }

    func start(_ kind: Kind) {
        guard case .idle = state else { return }
        state = .preparing
        Task {
            guard let area = await pickArea(kind) else {
                state = .idle
                return
            }
            await begin(area, countdown: prefs.recordCountdown)
        }
    }

    /// Bắt đầu quay một vùng đã biết (tự kiểm thử gọi thẳng).
    func begin(_ area: Area, countdown useCountdown: Bool) async {
        state = .preparing
        if useCountdown {
            let countdown = CountdownWindow(centeredIn: area.cocoaFrame)
            self.countdown = countdown
            let go = await countdown.run()
            self.countdown = nil
            guard go else {
                state = .idle
                return
            }
        }
        var keep: Set<CGWindowID> = []
        if prefs.recordShowClicks {
            let ripple = ClickRippleWindow(screenFrame: area.screenFrame)
            ripple.show()
            self.ripple = ripple
            keep.insert(ripple.windowID)
        }
        do {
            failure = nil
            _ = try await recorder.start(display: area.displayID, rect: area.rect, fps: prefs.recordFPS,
                                         audio: prefs.recordAudio, keep: keep, engine: engine)
        } catch {
            tearDown()
            state = .idle
            coordinator.showError("Không quay được", error)
            return
        }
        if area.rect != nil {
            let frame = RecordingFrameWindow(around: area.cocoaFrame)
            frame.show()
            self.frame = frame
        }
        let start = Date()
        state = .recording(start)
        onRecordingChanged?(start)
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { Task { await self?.stop() } }
        }
        selftest("record: bắt đầu \(area.rect.map { "\($0)" } ?? "màn hình") fps=\(prefs.recordFPS) audio=\(prefs.recordAudio)")
    }

    /// Dừng quay (hoặc huỷ đếm ngược). Clip dưới 0,5 giây bị bỏ.
    func stop() async {
        switch state {
        case .preparing:
            countdown?.cancel()
            return
        case .recording(let start):
            state = .stopping
            let url: URL
            do {
                url = try await recorder.stop()
            } catch {
                finishStop()
                coordinator.showError("Không lưu được video", error)
                return
            }
            finishStop()
            let duration = (try? await AVURLAsset(url: url).load(.duration).seconds) ?? 0
            selftest("record: dừng, \(String(format: "%.2f", duration)) s")
            guard duration >= 0.5 else {
                try? FileManager.default.removeItem(at: url)
                return
            }
            if prefs.playSound { OutputService.playSound() }
            let (final, result) = await output.deliver(url, startedAt: start)
            if let failure { coordinator.showError("Quay bị dừng", failure) }
            if let error = result.error { coordinator.showError("Không lưu được file video", error) }
            onFinished?(VideoClip(url: final, duration: duration, isSaved: result.fileURL != nil), result)
        case .idle, .stopping:
            return
        }
    }

    private func finishStop() {
        tearDown()
        state = .idle
        onRecordingChanged?(nil)
    }

    private func tearDown() {
        frame?.close()
        frame = nil
        ripple?.close()
        ripple = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
    }

    private func pickArea(_ kind: Kind) async -> Area? {
        switch kind {
        case .region:
            guard let (target, pixelRect) = await coordinator.selectArea(minPoints: 32, freeze: false) else { return nil }
            return Area(displayID: target.displayID, rect: target.pointRect(ofPixels: pixelRect),
                        cocoaFrame: target.cocoaFrame(ofPixels: pixelRect), screenFrame: target.frame)
        case .screen:
            guard CGPreflightScreenCaptureAccess() else {
                coordinator.onNeedsPermission?()
                return nil
            }
            let mouse = NSEvent.mouseLocation
            guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main,
                  let id = screen.displayID else { return nil }
            return Area(displayID: id, rect: nil, cocoaFrame: screen.frame, screenFrame: screen.frame)
        }
    }
}
