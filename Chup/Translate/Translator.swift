import Foundation
import NaturalLanguage
import Translation

/// Đoán ngôn ngữ và đặt tên ngôn ngữ bằng tiếng Việt.
enum Translator {
    /// Ngôn ngữ chiếm ưu thế và độ tin (0…1); `nil` khi không đoán được.
    static func detectLanguage(_ text: String) -> (language: Locale.Language, confidence: Double)? {
        let r = NLLanguageRecognizer()
        r.processString(text)
        guard let lang = r.dominantLanguage, lang != .undetermined else { return nil }
        let confidence = r.languageHypotheses(withMaximum: 1)[lang] ?? 0
        return (Locale.Language(identifier: lang.rawValue), confidence)
    }

    /// Hai mã cùng ngôn ngữ (bỏ qua vùng, riêng tiếng Trung phân biệt giản thể/phồn thể).
    static func sameLanguage(_ a: Locale.Language, _ b: Locale.Language) -> Bool {
        guard a.languageCode == b.languageCode else { return false }
        guard a.languageCode?.identifier == "zh" else { return true }
        return a.maximalIdentifier.contains("Hant") == b.maximalIdentifier.contains("Hant")
    }

    /// Mã các ngôn ngữ Translation hỗ trợ.
    static func supportedLanguageIDs() async -> [String] {
        await LanguageAvailability().supportedLanguages.map(\.minimalIdentifier)
    }

    /// "Tiếng Nhật", "Tiếng Anh (Anh)"…
    static func displayName(_ id: String) -> String {
        let name = Locale(identifier: "vi").localizedString(forIdentifier: id) ?? id
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}
