import ChupCore
import CoreGraphics
import CoreVideo
import QuartzCore

/// Xử lý từng khung của chụp cuộn: tín hiệu hàng → `ScrollStitcher` → chép dải mới vào `ScrollCanvas`.
/// Chỉ dùng trên hàng đợi khung của `ScrollFrameSource`.
final class ScrollProcessor: @unchecked Sendable {
    struct Update: @unchecked Sendable {
        var step: StitchStep
        /// Kích thước ảnh nếu kết thúc lúc này (pixel).
        var width: Int
        var height: Int
        /// Chỉ có khi ảnh vừa đổi.
        var preview: CGImage?
        /// Thời gian xử lý khung này.
        var millis: Double
        /// Chẩn đoán khi không khớp.
        var diagnostics = ""
    }

    private let stitcher: ScrollStitcher
    private let canvas = ScrollCanvas()
    private var columns: [Int] = []
    private(set) var frameCount = 0

    init(tuning: ScrollTuning = .init()) {
        stitcher = ScrollStitcher(tuning: tuning)
    }

    func process(_ buffer: CVPixelBuffer) -> Update {
        let t0 = CACurrentMediaTime()
        frameCount += 1
        let step = stitcher.add(signature(buffer))
        let rows = CVPixelBufferGetHeight(buffer)
        var preview: CGImage?
        switch step {
        case .first:
            canvas.setFirst(buffer)
            preview = canvas.preview()
        case .appended(_, let strip):
            canvas.append(buffer, rows: strip, footer: (rows - stitcher.stickyFooter)..<rows)
            preview = canvas.preview()
        default:
            break
        }
        return Update(step: step, width: canvas.width, height: stitcher.totalHeight, preview: preview,
                      millis: (CACurrentMediaTime() - t0) * 1000, diagnostics: step == .noMatch ? stitcher.diagnostics : "")
    }

    func compose() -> CGImage? {
        canvas.compose(footer: stitcher.stickyFooter)
    }

    /// Mẫu xám mỗi hàng tại các cột chia đều.
    private func signature(_ buffer: CVPixelBuffer) -> RowSignature {
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        // Lấy dày (tối đa 512 mẫu) để phân biệt các đoạn chỉ khác vài nét, như số dòng.
        if columns.isEmpty || columns.last! >= width {
            columns = RowSignature.sampleColumns(width: width, samples: min(512, max(8, width * 9 / 10)))
        }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else {
            return RowSignature(rows: height, samples: columns.count, values: [UInt8](repeating: 0, count: height * columns.count))
        }
        return RowSignature(bgra: base, height: height, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), columns: columns)
    }
}
