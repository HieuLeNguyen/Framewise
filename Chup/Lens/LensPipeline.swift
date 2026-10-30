import AppKit
import ChupCore
import Translation

/// Từ ảnh một vùng màn hình ra các khối dịch (toạ độ pixel của ảnh vùng, gốc trên-trái).
/// Dùng lại phần nhận chữ, gộp đoạn, lấy màu, co chữ của đợt B; thêm bộ đệm và giãn khối xuống.
@MainActor
final class LensPipeline {
    enum Phase { case recognizing, translating }

    struct Output {
        var blocks: [TranslationBlock] = []
        /// Mã ngôn ngữ nguồn đã đoán (để hiện "Anh → Việt").
        var source: String?
        /// Thông báo hiện trên thanh công cụ; `nil` khi mọi đoạn đều dịch được.
        var message: String?
        var needsLanguagePack = false
    }

    private let host: TranslationHost
    private var cache = TranslationCache()

    init(host: TranslationHost) { self.host = host }

    /// Ném `CancellationError` khi tác vụ bị huỷ giữa chừng. `partial` nhận các khối đã xong (thứ tự đọc)
    /// mỗi khi có thêm một khối, để khung hiện dần thay vì đợi cả trang.
    func run(_ image: CGImage, target targetID: String, progress: (Phase) -> Void,
             partial: @escaping ([TranslationBlock]) -> Void = { _ in }) async throws -> Output {
        progress(.recognizing)
        let t0 = Date()
        let lines: [RecognizedLine]
        defer { selftest("lens: tổng \(Int(Date().timeIntervalSince(t0) * 1000)) ms") }
        do {
            lines = try await TextRecognizer.recognize(image)
            selftest("lens: nhận chữ \(lines.count) dòng \(Int(Date().timeIntervalSince(t0) * 1000)) ms (\(image.width)x\(image.height))")
        } catch {
            return Output(message: "Không nhận được chữ")
        }
        try Task.checkCancellation()
        guard !lines.isEmpty else { return Output(message: "Không tìm thấy chữ") }

        let groups = TextBlockGrouper.group(lines)
        let target = Locale.Language(identifier: targetID)
        let targetName = Translator.displayName(targetID).lowercasedFirst
        var source: Locale.Language?
        if let guess = Translator.detectLanguage(groups.map(\.text).joined(separator: "\n")), guess.confidence >= 0.5 {
            if Translator.sameLanguage(guess.language, target) { return Output(message: "Đã là \(targetName)") }
            source = guess.language
            if await LanguageAvailability().status(from: guess.language, to: target) == .unsupported {
                let sourceName = Translator.displayName(guess.language.minimalIdentifier)
                return Output(message: "Chưa hỗ trợ dịch từ \(sourceName.lowercasedFirst) sang \(targetName)")
            }
        }
        let sourceID = source?.minimalIdentifier

        let snap = BitmapSnapshot(image)
        let canvas = CGSize(width: image.width, height: image.height)
        let bounds = CGRect(origin: .zero, size: canvas)
        let rects = groups.map(\.rect)
        var built: [Int: TranslationBlock] = [:]
        func add(_ i: Int, _ translated: String) {
            guard !translated.isEmpty, built[i] == nil else { return }
            let group = groups[i]
            let others = rects.enumerated().filter { $0.offset != i }.map(\.element)
            let background = BackgroundSampler.color(around: group.rect, in: snap)
            var rect = group.rect.insetBy(dx: -2, dy: -2).intersection(bounds)
            if group.lines.count == 1 {
                rect = TranslationLayout.expanded(rect, text: translated, lineHeight: group.lineHeight, lineCount: 1,
                                                  others: others, canvas: canvas)
            } else {
                rect = TranslationLayout.expandedDown(rect, text: translated, lineHeight: group.lineHeight,
                                                      others: others, snap: snap, background: background)
            }
            built[i] = TranslationBlock(rect: rect, original: group.text, translated: translated,
                                        background: background, lineHeight: Double(group.lineHeight))
        }
        func current() -> [TranslationBlock] { built.keys.sorted().compactMap { built[$0] } }

        // Đoạn đã có trong bộ đệm hiện ngay; chỉ dịch những đoạn còn thiếu.
        var missing: [Int] = []
        for (i, g) in groups.enumerated() {
            if let t = cache[source: sourceID, target: targetID, text: g.text] { add(i, t) } else { missing.append(i) }
        }
        if !built.isEmpty { partial(current()) }
        if !missing.isEmpty {
            progress(.translating)
            let t1 = Date()
            defer { selftest("lens: dịch \(missing.count) đoạn \(Int(Date().timeIntervalSince(t1) * 1000)) ms") }
            do {
                _ = try await host.translate(missing.map { groups[$0].text }, from: source, to: target) { [self] k, t in
                    let i = missing[k]
                    cache[source: sourceID, target: targetID, text: groups[i].text] = t
                    add(i, t)
                    partial(current())
                }
            } catch {
                return Self.output(for: error, targetName: targetName)
            }
        }
        try Task.checkCancellation()

        var out = Output(source: sourceID)
        out.blocks = current()
        let failed = groups.count - out.blocks.count
        if out.blocks.isEmpty {
            out.message = "Không dịch được chữ này"
        } else if failed > 0 {
            out.message = "Không dịch được \(failed) đoạn"
        }
        return out
    }

    private static func output(for error: Error, targetName: String) -> Output {
        if case TranslationHost.Failure.cancelled = error { return Output() }
        if TranslationError.unsupportedLanguagePairing ~= error || TranslationError.unsupportedSourceLanguage ~= error
            || TranslationError.unsupportedTargetLanguage ~= error {
            return Output(message: "Chưa hỗ trợ dịch sang \(targetName)")
        }
        if TranslationError.unableToIdentifyLanguage ~= error { return Output(message: "Không nhận ra ngôn ngữ") }
        if #available(macOS 26, *), TranslationError.notInstalled ~= error || TranslationError.alreadyCancelled ~= error {
            return Output(message: "Cần tải gói ngôn ngữ", needsLanguagePack: true)
        }
        return Output(message: "Không dịch được: \(error.localizedDescription)")
    }
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
