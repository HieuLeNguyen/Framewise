import AppKit
import SwiftUI
import Translation

/// Cầu nối tới Translation của Apple. Mọi lần dịch đi qua `.translationTask` (có từ macOS 15);
/// thiếu gói ngôn ngữ thì macOS tự hiện hộp thoại tải. Gắn `view` vào một cửa sổ đang hiện.
@MainActor
final class TranslationHost {
    enum Failure: Error { case busy, cancelled }

    private let model = HostModel()
    let view: NSView

    init() {
        let hosting = NSHostingView(rootView: HostView(model: model))
        hosting.sizingOptions = []
        hosting.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        view = hosting
    }

    /// Dịch theo lô; phần tử `nil` là đoạn dịch lỗi.
    func translate(_ texts: [String], from source: Locale.Language?, to target: Locale.Language) async throws -> [String?] {
        guard model.job == nil else { throw Failure.busy }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                model.job = HostModel.Job(texts: texts, continuation: continuation)
                let config = TranslationSession.Configuration(source: source, target: target)
                if model.config?.source == config.source, model.config?.target == config.target {
                    model.config?.invalidate()          // cùng cặp: chạy lại tác vụ
                } else {
                    model.config = config
                }
            }
        } onCancel: {
            Task { @MainActor [model] in model.finish(.failure(Failure.cancelled)) }
        }
    }
}

@MainActor @Observable
private final class HostModel {
    struct Job {
        let texts: [String]
        let continuation: CheckedContinuation<[String?], Error>
    }

    var config: TranslationSession.Configuration?
    @ObservationIgnored var job: Job?

    func finish(_ result: Result<[String?], Error>) {
        guard let job else { return }
        self.job = nil
        job.continuation.resume(with: result)
    }

    func run(_ session: TranslationSession) async {
        guard let job else { return }
        // TranslationSession không Sendable nhưng chỉ dùng tuần tự trong tác vụ này.
        nonisolated(unsafe) let session = session
        let texts = job.texts
        do {
            nonisolated(unsafe) let requests = texts.enumerated().map {
                TranslationSession.Request(sourceText: $1, clientIdentifier: String($0))
            }
            let responses = try await session.translations(from: requests)
            var out = [String?](repeating: nil, count: texts.count)
            for r in responses { if let i = r.clientIdentifier.flatMap(Int.init), out.indices.contains(i) { out[i] = r.targetText } }
            finish(.success(out))
        } catch {
            // Lỗi của cả phiên thì báo luôn; không thì thử lại từng đoạn.
            guard texts.count > 1, !Self.isFatal(error) else { return finish(.failure(error)) }
            var out = [String?]()
            for t in texts { out.append(try? await session.translate(t).targetText) }
            finish(out.allSatisfy { $0 == nil } ? .failure(error) : .success(out))
        }
    }
}

extension HostModel {
    /// Lỗi của cả phiên (huỷ, thiếu gói, cặp không hỗ trợ): thử lại từng đoạn cũng vô ích.
    nonisolated static func isFatal(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if #available(macOS 26, *), TranslationError.alreadyCancelled ~= error || TranslationError.notInstalled ~= error { return true }
        return TranslationError.unsupportedLanguagePairing ~= error || TranslationError.unsupportedSourceLanguage ~= error
            || TranslationError.unsupportedTargetLanguage ~= error || TranslationError.unableToIdentifyLanguage ~= error
    }
}

private struct HostView: View {
    let model: HostModel
    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .translationTask(model.config) { session in await model.run(session) }
    }
}
