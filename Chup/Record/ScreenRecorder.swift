import AppKit
import AVFoundation
import ChupCore
import ScreenCaptureKit

/// Quay một vùng (hoặc cả màn hình) ra file .mp4 H.264 bằng `SCRecordingOutput`.
/// Mọi cửa sổ của Framewise bị loại khỏi video, trừ các cửa sổ trong `keep` (vòng cú bấm).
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
    /// Tăng mỗi lượt quay, để hạn chờ của lượt cũ không chạm lượt mới.
    private var generation = 0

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
        (config.width, config.height) = RecordGeometry.outputSize(points: area.size, scale: scale)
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
        generation += 1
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
            // Luồng đã dừng vì lỗi thì có thể không còn báo "ghi xong": chờ tối đa 5 giây.
            let generation = self.generation
            try await withCheckedThrowingContinuation { c in
                finished = c
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(5))
                    if self.generation == generation { self.finish(nil) }
                }
            }
        }
        output = nil
        if let finishError { throw finishError }
        return url
    }

    var isRecording: Bool { stream != nil }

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
