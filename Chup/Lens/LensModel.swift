import AppKit
import ChupCore

/// Trạng thái của một khung dịch, dùng chung cho `LensView` và thanh công cụ.
@MainActor @Observable
final class LensModel {
    enum Phase { case recognizing, translating, shown }

    var phase: Phase = .recognizing
    /// Khối dịch theo thứ tự đọc, toạ độ pixel của ảnh vùng (gốc trên-trái).
    var blocks: [TranslationBlock] = []
    var message: String?
    var needsLanguagePack = false
    /// "Anh → Việt"
    var pairName: String?
    var selection = LensSelection()
    var pinned = false
    /// Đang giữ ⌥: hiện toàn bộ chữ gốc.
    var showOriginal = false
    /// Khối đang rê chuột lên.
    var hovered: Int?
    /// Nút vừa copy ("copy" hoặc "original"), đổi nhãn thành "Đã copy" trong 1,5 giây.
    var copied: String?

    var hasSelection: Bool { !selection.indices.isEmpty }

    /// Khối được copy: các khối chọn, không chọn thì tất cả.
    var copyTargets: [TranslationBlock] {
        hasSelection ? blocks.enumerated().filter { selection.indices.contains($0.offset) }.map(\.element) : blocks
    }

    static func pairName(source: String?, target: String) -> String? {
        guard let source else { return nil }
        func short(_ id: String) -> String {
            let name = Translator.displayName(id)
            return name.hasPrefix("Tiếng ") ? String(name.dropFirst(6)) : name
        }
        return "\(short(source)) → \(short(target))"
    }
}
