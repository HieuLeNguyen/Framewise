import CoreGraphics
import ChupCore
import Vision

/// Nhận chữ trên máy bằng Vision. Ảnh rất cao (trang dài) được nhận dạng theo từng đoạn chồng mép.
enum TextRecognizer {
    static func recognize(_ image: CGImage) async throws -> [RecognizedLine] {
        let tiles = OCRTiling.tiles(width: image.width, height: image.height)
        var lines: [RecognizedLine] = []
        for tile in tiles {
            try Task.checkCancellation()
            let part = tiles.count == 1 ? image
                : image.cropping(to: CGRect(x: 0, y: tile.y, width: image.width, height: tile.height))
            guard let part else { continue }
            for var line in try await recognizeWhole(part) {
                line.rect.origin.y += CGFloat(tile.y)
                if tile.keeps(line.rect) { lines.append(line) }
            }
        }
        return lines
    }

    private static func recognizeWhole(_ image: CGImage) async throws -> [RecognizedLine] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        let size = CGSize(width: image.width, height: image.height)
        let observations = try await request.perform(on: image)
        return observations.compactMap { o in
            guard let best = o.topCandidates(1).first, !best.string.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return RecognizedLine(text: best.string, rect: o.boundingBox.toImageCoordinates(size, origin: .upperLeft),
                                  confidence: Double(best.confidence))
        }
    }
}
