import CoreMedia
import ScreenCaptureKit

/// Luồng khung của một vùng cho chụp cuộn: khoảng 15 khung/giây, BGRA sRGB, không con trỏ,
/// không cửa sổ của Framewise. Màn hình đứng yên thì ScreenCaptureKit không gửi khung mới.
final class ScrollFrameSource: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    /// Hàng đợi nối tiếp nhận khung; xử lý khung chạy luôn trên hàng đợi này.
    let queue = DispatchQueue(label: "com.nguyenvanhieu.Chup.scroll-frames", qos: .userInitiated)
    /// Gọi trên `queue` với mỗi khung hoàn chỉnh. Gán trước khi `start`.
    var onFrame: ((CVPixelBuffer) -> Void)?
    /// Luồng dừng ngoài ý muốn (màn hình bị rút, mất quyền…). Gọi ngoài luồng chính.
    var onFailure: ((Error) -> Void)?

    private var stream: SCStream?

    /// `rect` theo điểm, gốc trên-trái của màn hình. Trả về kích thước khung (pixel).
    @MainActor
    func start(display id: CGDirectDisplayID, rect: CGRect, engine: CaptureEngine) async throws -> (width: Int, height: Int) {
        let (filter, scale) = try await engine.regionFilter(display: id)
        let config = SCStreamConfiguration()
        config.sourceRect = rect
        config.width = Int((rect.width * scale).rounded())
        config.height = Int((rect.height * scale).rounded())
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.colorSpaceName = CGColorSpace.sRGB
        config.showsCursor = false
        config.captureResolution = .best
        config.minimumFrameInterval = CMTime(value: 1, timescale: 15)
        config.queueDepth = 3
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
        return (config.width, config.height)
    }

    @MainActor
    func stop() async {
        let stream = self.stream
        self.stream = nil
        try? await stream?.stopCapture()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let buffer = sampleBuffer.imageBuffer else { return }
        onFrame?(buffer)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onFailure?(error)
    }
}
