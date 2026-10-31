import AppKit
import AVFoundation
import ScreenCaptureKit

/// Quay một vùng (hoặc cả màn hình) ra file .mp4 H.264 bằng `SCRecordingOutput`.
/// Mọi cửa sổ của Chụp bị loại khỏi video, trừ các cửa sổ trong `keep` (vòng cú bấm).
@MainActor
final class ScreenRecorder: NSObject {
    enum Failure: LocalizedError {
        case notRecording

        var errorDescription: String? { "Không có video nào đang quay." }
    }

    /// Luồng quay dừng ngoài ý muốn (màn hình bị rút, mất quyền…).
    var onFailure: ((Error) -> Void)?

    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var url: URL?
    private var finished: CheckedContinuation<Void, Error>?
    private var finishError: Error?
    private var didFinish = false

    static var temporaryFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Recordings", isDirectory: true)
    }

    /// `rect` theo điểm, gốc trên-trái của màn hình; `nil` là cả màn hình. Trả về file tạm đang ghi.
    func start(display id: CGDirectDisplayID, rect: CGRect?, fps: Int, audio: Bool,
               keep: Set<CGWindowID> = [], engine: CaptureEngine) async throws -> URL {
        let (filter, scale) = try await engine.regionFilter(display: id, keeping: keep)
        let config = SCStreamConfiguration()
        let area = rect ?? CGRect(origin: .zero, size: filter.contentRect.size)
        if let rect { config.sourceRect = rect }
        config.width = Self.even(area.width * scale)
        config.height = Self.even(area.height * scale)
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(fps))
        config.showsCursor = true
        config.capturesAudio = audio
        config.excludesCurrentProcessAudio = true
        config.queueDepth = 6

        try FileManager.default.createDirectory(at: Self.temporaryFolder, withIntermediateDirectories: true)
        let url = Self.temporaryFolder.appendingPathComponent("\(UUID().uuidString).mp4")
        let recConfig = SCRecordingOutputConfiguration()
        recConfig.outputURL = url
        recConfig.outputFileType = .mp4
        recConfig.videoCodecType = .h264
        let output = SCRecordingOutput(configuration: recConfig, delegate: self)
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addRecordingOutput(output)
        didFinish = false
        finishError = nil
        try await stream.startCapture()
        self.stream = stream
        self.output = output
        self.url = url
        return url
    }

    /// Dừng và chờ file được ghi xong.
    func stop() async throws -> URL {
        guard let stream, let url else { throw Failure.notRecording }
        self.stream = nil
        self.url = nil
        try? await stream.stopCapture()
        if !didFinish {
            try await withCheckedThrowingContinuation { finished = $0 }
        }
        output = nil
        if let finishError { throw finishError }
        return url
    }

    var isRecording: Bool { stream != nil }

    /// Chiều video: pixel làm tròn xuống số chẵn (H.264 cần), tối thiểu 2.
    private static func even(_ v: CGFloat) -> Int { max(2, Int(v) / 2 * 2) }

    private func finish(_ error: Error?) {
        didFinish = true
        if let error, finishError == nil { finishError = error }
        finished?.resume()
        finished = nil
    }
}

extension ScreenRecorder: SCRecordingOutputDelegate {
    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in self.finish(nil) }
    }

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in self.finish(error) }
    }
}

extension ScreenRecorder: SCStreamDelegate {
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        let id = ObjectIdentifier(stream)
        Task { @MainActor in
            guard let current = self.stream, ObjectIdentifier(current) == id else { return }
            self.onFailure?(error)
        }
    }
}
