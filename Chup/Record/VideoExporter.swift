import AVFoundation
import ChupCore
import ImageIO
import UniformTypeIdentifiers

/// Xuất clip: GIF (12 khung/giây, rộng ≤ 800 px, lặp vô hạn) hoặc MP4 đã cắt. Chạy ngoài luồng chính, huỷ được.
enum VideoExporter {
    enum Failure: LocalizedError {
        case noVideoTrack, cannotCreateFile, exportFailed(String)

        var errorDescription: String? {
            switch self {
            case .noVideoTrack: "File không có hình."
            case .cannotCreateFile: "Không tạo được file."
            case .exportFailed(let reason): reason
            }
        }
    }

    /// Thời lượng clip (giây); 0 nếu không đọc được.
    static func duration(of url: URL) async -> Double {
        (try? await AVURLAsset(url: url).load(.duration).seconds) ?? 0
    }

    /// Khung hình gần đầu clip, làm ảnh thẻ.
    static func poster(of url: URL) async -> CGImage? {
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.appliesPreferredTrackTransform = true
        return try? await gen.image(at: CMTime(seconds: 0.1, preferredTimescale: 600)).image
    }

    /// `progress` nhận 0…1 sau mỗi khung. Trả về số khung đã ghi.
    @discardableResult
    static func exportGIF(url: URL, range: ClosedRange<Double>?, to dest: URL,
                          progress: @escaping @Sendable (Double) -> Void) async throws -> Int {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Failure.noVideoTrack }
        let natural = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let source = natural.applying(transform)
        let plan = GIFPlan(duration: duration, range: range, source: CGSize(width: abs(source.width), height: abs(source.height)))

        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = plan.size
        let tolerance = CMTime(seconds: plan.delay / 2, preferredTimescale: 600)
        gen.requestedTimeToleranceBefore = tolerance
        gen.requestedTimeToleranceAfter = tolerance

        guard let file = CGImageDestinationCreateWithURL(dest as CFURL, UTType.gif.identifier as CFString, plan.times.count, nil)
        else { throw Failure.cannotCreateFile }
        CGImageDestinationSetProperties(file, [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0],
        ] as CFDictionary)
        let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: plan.delay,
                                                          kCGImagePropertyGIFUnclampedDelayTime: plan.delay]] as CFDictionary
        var written = 0
        let times = plan.times.map { CMTime(seconds: $0, preferredTimescale: 600) }
        for await result in gen.images(for: times) {
            try Task.checkCancellation()
            if let image = try? result.image {
                CGImageDestinationAddImage(file, image, frameProps)
                written += 1
            }
            progress(Double(written) / Double(times.count))
        }
        guard written > 0, CGImageDestinationFinalize(file) else {
            try? FileManager.default.removeItem(at: dest)
            throw Failure.exportFailed("Không tạo được GIF.")
        }
        return written
    }

    /// Cắt `range` ra file MP4 mới. Thử chép thẳng luồng (nhanh, không giảm chất lượng); không được thì mã hoá lại.
    static func exportMP4(url: URL, range: ClosedRange<Double>, to dest: URL,
                          progress: @escaping @Sendable (Double) -> Void) async throws {
        let asset = AVURLAsset(url: url)
        let timeRange = CMTimeRange(start: CMTime(seconds: range.lowerBound, preferredTimescale: 600),
                                    end: CMTime(seconds: range.upperBound, preferredTimescale: 600))
        var lastError: Error?
        for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality] {
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
            session.timeRange = timeRange
            try? FileManager.default.removeItem(at: dest)
            let states = session.states(updateInterval: 0.1)
            let watcher = Task {
                for await state in states {
                    if case .exporting(let p) = state { progress(p.fractionCompleted) }
                }
            }
            defer { watcher.cancel() }
            do {
                let t0 = Date()
                try await session.export(to: dest, as: .mp4)
                selftest("export: \(preset) \(Int(Date().timeIntervalSince(t0) * 1000)) ms")
                progress(1)
                return
            } catch is CancellationError {
                try? FileManager.default.removeItem(at: dest)
                throw CancellationError()
            } catch {
                selftest("export: \(preset) lỗi \(error)")
                lastError = error
            }
        }
        try? FileManager.default.removeItem(at: dest)
        throw lastError ?? Failure.exportFailed("Không xuất được MP4.")
    }
}
