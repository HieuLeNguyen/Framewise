import CoreGraphics
import Vision

/// Một dòng chữ nhận được; `rect` là pixel ảnh gốc, gốc trên-trái.
struct RecognizedLine: Sendable, Equatable {
    var text: String
    var rect: CGRect
    var confidence: Double
}

/// Nhận chữ trên máy bằng Vision.
enum TextRecognizer {
    static func recognize(_ image: CGImage) async throws -> [RecognizedLine] {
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
