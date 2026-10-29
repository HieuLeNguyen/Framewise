import AppKit
import ChupCore
import Translation

/// Nhận chữ và dịch trong một trình chỉnh sửa. Bản dịch thành các khối `translation` ở đầu tài liệu,
/// thêm bằng một bước hoàn tác.
@MainActor @Observable
final class TranslateController {
    enum Phase: Equatable { case idle, recognizing, translating }

    private(set) var phase: Phase = .idle
    /// Thông báo ngắn ở thanh dưới (tự ẩn).
    private(set) var message: String?
    /// Lỗi thiếu gói ngôn ngữ: hiện nút "Quản lý gói ngôn ngữ…".
    private(set) var needsLanguagePack = false
    /// Kết quả nhận chữ, dùng lại cho Copy chữ và dịch lại.
    var cachedLines: [RecognizedLine]?

    @ObservationIgnored let host = TranslationHost()
    @ObservationIgnored private let state: EditorState
    @ObservationIgnored private let prefs: Preferences
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var messageTask: Task<Void, Never>?

    init(state: EditorState, prefs: Preferences) {
        self.state = state
        self.prefs = prefs
    }

    var isBusy: Bool { phase != .idle }
    var targetID: String { prefs.translateTarget }
    var hasTranslation: Bool { state.document.annotations.contains { $0.isTranslation } }
    var canCopyText: Bool { cachedLines?.isEmpty == false || hasTranslation }

    /// Dịch cả ảnh; đã có bản dịch thì thay (một bước hoàn tác).
    func start() {
        guard !isBusy, !state.readOnly else { return }
        task = Task { await run() }
    }

    func cancel() {
        task?.cancel()
        task = nil
        phase = .idle
    }

    func setShowTranslation(_ show: Bool) {
        guard state.document.showTranslation != show else { return }
        var doc = state.document
        doc.showTranslation = show
        state.commit(doc)
    }

    /// Copy chữ dịch (khi đang hiện bản dịch) hoặc chữ gốc.
    func copyText() {
        let doc = state.document
        if doc.showTranslation, hasTranslation {
            let blocks = doc.annotations.compactMap(\.translationBlock).sorted { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }
            return put(blocks.map(\.translated).joined(separator: "\n\n"))
        }
        Task {
            guard let lines = await recognized(), !lines.isEmpty else { return show("Không tìm thấy chữ trong ảnh") }
            put(TextBlockGrouper.group(lines).map(\.text).joined(separator: "\n\n"))
        }
    }

    // MARK: - Chạy

    private func run() async {
        defer { phase = .idle; task = nil }
        needsLanguagePack = false
        guard let lines = await recognized() else { return }
        guard !lines.isEmpty else { return show("Không tìm thấy chữ trong ảnh") }
        let blocks = TextBlockGrouper.group(lines)
        let target = Locale.Language(identifier: prefs.translateTarget)
        let targetName = Translator.displayName(prefs.translateTarget)

        var source: Locale.Language?
        if let guess = Translator.detectLanguage(blocks.map(\.text).joined(separator: "\n")), guess.confidence >= 0.5 {
            if Translator.sameLanguage(guess.language, target) { return show("Ảnh đã là \(targetName.lowercasedFirst)") }
            source = guess.language
            if await LanguageAvailability().status(from: guess.language, to: target) == .unsupported {
                return show("Chưa hỗ trợ dịch từ \(Translator.displayName(guess.language.minimalIdentifier).lowercasedFirst) sang \(targetName.lowercasedFirst)")
            }
        }

        phase = .translating
        let results: [String?]
        do {
            results = try await host.translate(blocks.map(\.text), from: source, to: target)
        } catch {
            return report(error)
        }
        guard !Task.isCancelled else { return }

        let snapshot = BitmapSnapshot(state.base)
        var added: [Annotation] = []
        let canvas = state.document.canvasSize
        for (block, translated) in zip(blocks, results) {
            guard let translated, !translated.isEmpty else { continue }
            let tight = block.rect.insetBy(dx: -2, dy: -2).intersection(CGRect(origin: .zero, size: canvas))
            let rect = TranslationLayout.expanded(tight, text: translated, lineHeight: block.lineHeight, lineCount: block.lines.count,
                                                  others: blocks.map(\.rect).filter { $0 != block.rect }, canvas: canvas)
            let tb = TranslationBlock(rect: rect, original: block.text, translated: translated,
                                      background: BackgroundSampler.color(around: block.rect, in: snapshot),
                                      lineHeight: Double(block.lineHeight))
            added.append(Annotation(kind: .translation(tb), style: AnnotationStyle()))
        }
        guard !added.isEmpty else { return show("Không dịch được chữ trong ảnh") }
        var doc = state.document
        doc.annotations.removeAll { $0.isTranslation }
        doc.annotations.insert(contentsOf: added, at: 0)
        doc.showTranslation = true
        state.selection = nil
        state.commit(doc)
        let failed = results.count - added.count
        if failed > 0 { show("Không dịch được \(failed) đoạn") }
    }

    /// Nhận chữ (hoặc dùng kết quả cũ). `nil` khi bị huỷ hoặc lỗi.
    private func recognized() async -> [RecognizedLine]? {
        if let cachedLines { return cachedLines }
        phase = .recognizing
        do {
            let lines = try await TextRecognizer.recognize(state.base)
            guard !Task.isCancelled else { return nil }
            cachedLines = lines
            return lines
        } catch {
            show("Không nhận được chữ: \(error.localizedDescription)")
            return nil
        }
    }

    private func report(_ error: Error) {
        if error is CancellationError { return }
        if case TranslationHost.Failure.cancelled = error { return }
        if TranslationError.unsupportedLanguagePairing ~= error || TranslationError.unsupportedSourceLanguage ~= error
            || TranslationError.unsupportedTargetLanguage ~= error {
            return show("Chưa hỗ trợ dịch sang \(Translator.displayName(prefs.translateTarget).lowercasedFirst)")
        }
        if TranslationError.unableToIdentifyLanguage ~= error { return show("Không nhận ra ngôn ngữ của chữ trong ảnh") }
        if #available(macOS 26, *), TranslationError.notInstalled ~= error || TranslationError.alreadyCancelled ~= error {
            needsLanguagePack = true
            return show("Cần tải gói ngôn ngữ để dịch", seconds: 10)
        }
        show("Không dịch được: \(error.localizedDescription)")
    }

    private func show(_ text: String, seconds: Double = 4) {
        message = text
        messageTask?.cancel()
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.message = nil
            self?.needsLanguagePack = false
        }
    }

    private func put(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        show("Đã copy chữ", seconds: 2)
    }

    static func openLanguageSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

extension Annotation {
    var translationBlock: TranslationBlock? { if case let .translation(b) = kind { b } else { nil } }
    var isTranslation: Bool { translationBlock != nil }
}

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
