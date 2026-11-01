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
                      millis: (CACurrentMediaTime() - t0) * 1000)
    }

    func compose() -> CGImage? {
        canvas.compose(footer: stitcher.stickyFooter)
    }

    /// 64 mẫu xám mỗi hàng tại các cột chia đều (bỏ 4 % mỗi mép).
    private func signature(_ buffer: CVPixelBuffer) -> RowSignature {
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        if columns.isEmpty || columns.last! >= width { columns = RowSignature.sampleColumns(width: width) }
        let samples = columns.count
        var values = [UInt8](repeating: 0, count: height * samples)
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else {
            return RowSignature(rows: height, samples: samples, values: values)
        }
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        columns.withUnsafeBufferPointer { cols in
            values.withUnsafeMutableBufferPointer { out in
                for y in 0..<height {
                    let row = base + y * stride
                    for i in 0..<samples {
                        let px = row + cols[i] * 4   // BGRA
                        out[y * samples + i] = UInt8((77 * Int(px[2]) + 150 * Int(px[1]) + 29 * Int(px[0])) >> 8)
                    }
                }
            }
        }
        return RowSignature(rows: height, samples: samples, values: values)
    }
}
