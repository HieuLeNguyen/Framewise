import Foundation

/// Việc làm ngay sau mỗi lần chụp.
public enum AfterCaptureAction: String, CaseIterable, Sendable { case stack, editor, nothing }

/// Nút được tô trên thanh công cụ ⌘⇧5 (nút dùng lần trước).
public enum ToolbarMode: String, CaseIterable, Sendable { case region, window, screen, scroll, recordRegion, recordScreen }

public enum RetentionPolicy: Int, CaseIterable, Sendable {
    case days7 = 7, days30 = 30, days90 = 90, forever = 0
    public var interval: TimeInterval? { self == .forever ? nil : TimeInterval(rawValue) * 86_400 }
}

/// Bọc UserDefaults có kiểu rõ ràng. Mọi giá trị mặc định nằm ở một chỗ.
public final class Preferences: @unchecked Sendable {
    private enum Key {
        static let format = "format", autoSave = "autoSave", copyToClipboard = "copyToClipboard"
        static let windowShadow = "windowShadow", playSound = "playSound", retention = "retentionDays"
        static let saveFolderBookmark = "saveFolderBookmark", onboarding = "hasCompletedOnboarding"
        static let freezeScreen = "freezeScreen"
        static let openEditorAfterCapture = "openEditorAfterCapture", annotationShadow = "annotationShadow"
        static let afterCapture = "afterCapture", overlayPosition = "overlayPosition", overlayAutoHide = "overlayAutoHide"
        static let translateTarget = "translateTarget", autoTranslate = "autoTranslate"
        static let recordAudio = "recordAudio", recordShowClicks = "recordShowClicks", recordCountdown = "recordCountdown"
        static let recordFPS = "recordFPS", lastToolbarMode = "lastToolbarMode"
        static let shortcutGuideShown = "shortcutGuideShown"
        static func style(_ tool: EditorTool) -> String { "style.\(tool.rawValue)" }
    }
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.format: ImageFormat.png.rawValue, Key.autoSave: true, Key.copyToClipboard: true,
            Key.windowShadow: true, Key.playSound: true, Key.retention: RetentionPolicy.days30.rawValue,
            Key.onboarding: false, Key.freezeScreen: false,
            Key.openEditorAfterCapture: false, Key.annotationShadow: true,
            Key.overlayPosition: OverlayPosition.bottomLeft.rawValue, Key.overlayAutoHide: 6,
            Key.autoTranslate: false,
            Key.recordAudio: false, Key.recordShowClicks: true, Key.recordCountdown: true, Key.recordFPS: 30,
        ])
    }

    public var format: ImageFormat {
        get { ImageFormat(rawValue: defaults.string(forKey: Key.format) ?? "") ?? .png }
        set { defaults.set(newValue.rawValue, forKey: Key.format) }
    }
    public var autoSave: Bool { get { defaults.bool(forKey: Key.autoSave) } set { defaults.set(newValue, forKey: Key.autoSave) } }
    public var copyToClipboard: Bool { get { defaults.bool(forKey: Key.copyToClipboard) } set { defaults.set(newValue, forKey: Key.copyToClipboard) } }
    public var windowShadow: Bool { get { defaults.bool(forKey: Key.windowShadow) } set { defaults.set(newValue, forKey: Key.windowShadow) } }
    public var playSound: Bool { get { defaults.bool(forKey: Key.playSound) } set { defaults.set(newValue, forKey: Key.playSound) } }
    public var retention: RetentionPolicy {
        get { RetentionPolicy(rawValue: defaults.integer(forKey: Key.retention)) ?? .days30 }
        set { defaults.set(newValue.rawValue, forKey: Key.retention) }
    }
    public var saveFolderBookmark: Data? { get { defaults.data(forKey: Key.saveFolderBookmark) } set { defaults.set(newValue, forKey: Key.saveFolderBookmark) } }
    /// Đóng băng màn hình khi chọn vùng. Mặc định tắt để video/animation vẫn chạy trong lúc chọn.
    public var freezeScreen: Bool { get { defaults.bool(forKey: Key.freezeScreen) } set { defaults.set(newValue, forKey: Key.freezeScreen) } }
    /// Chụp xong mở thẳng trình chỉnh sửa thay vì hiện thẻ ở góc.
    public var openEditorAfterCapture: Bool { get { defaults.bool(forKey: Key.openEditorAfterCapture) } set { defaults.set(newValue, forKey: Key.openEditorAfterCapture) } }
    /// Chưa từng đặt thì chuyển từ khoá cũ `openEditorAfterCapture`.
    public var afterCapture: AfterCaptureAction {
        get {
            if let raw = defaults.string(forKey: Key.afterCapture), let v = AfterCaptureAction(rawValue: raw) { return v }
            return openEditorAfterCapture ? .editor : .stack
        }
        set { defaults.set(newValue.rawValue, forKey: Key.afterCapture) }
    }
    public var overlayPosition: OverlayPosition {
        get { OverlayPosition(rawValue: defaults.string(forKey: Key.overlayPosition) ?? "") ?? .bottomLeft }
        set { defaults.set(newValue.rawValue, forKey: Key.overlayPosition) }
    }
    /// Số giây trước khi chồng thẻ tự ẩn; 0 = không tự ẩn.
    public var overlayAutoHide: Int { get { defaults.integer(forKey: Key.overlayAutoHide) } set { defaults.set(newValue, forKey: Key.overlayAutoHide) } }
    /// Ngôn ngữ đích khi dịch (mã BCP-47). Chưa đặt thì theo ngôn ngữ hệ thống.
    public var translateTarget: String {
        get { defaults.string(forKey: Key.translateTarget)
              ?? Self.defaultTranslateTarget(preferred: Locale.preferredLanguages, supported: Self.commonTranslateTargets) }
        set { defaults.set(newValue, forKey: Key.translateTarget) }
    }
    /// Chụp xong tự nhận chữ, có chữ tiếng khác thì mở trình chỉnh sửa và dịch.
    public var autoTranslate: Bool { get { defaults.bool(forKey: Key.autoTranslate) } set { defaults.set(newValue, forKey: Key.autoTranslate) } }

    /// Ngôn ngữ Translation hỗ trợ (macOS 26); chỉ dùng để chọn mặc định, danh sách thật lấy lúc chạy.
    public static let commonTranslateTargets = ["ar", "de", "en", "es", "fr", "hi", "id", "it", "ja", "ko", "ms", "nl",
                                                "pl", "pt", "ru", "sv", "th", "tr", "uk", "vi", "zh", "zh-TW"]

    /// Ngôn ngữ ưu tiên đầu tiên có trong `supported` (khớp nguyên mã, rồi ngôn ngữ-vùng, rồi ngôn ngữ); không có thì `vi`.
    public static func defaultTranslateTarget(preferred: [String], supported: [String]) -> String {
        for id in preferred {
            let parts = Locale.Language(identifier: id)
            let code = parts.languageCode?.identifier ?? id
            let region = parts.region?.identifier
            let candidates = [id, region.map { "\(code)-\($0)" }, code].compactMap { $0 }
            if let hit = candidates.first(where: supported.contains) { return hit }
        }
        return "vi"
    }

    /// Quay kèm âm thanh hệ thống (không bao giờ ghi micro).
    public var recordAudio: Bool { get { defaults.bool(forKey: Key.recordAudio) } set { defaults.set(newValue, forKey: Key.recordAudio) } }
    /// Vẽ vòng tròn tại mỗi cú bấm chuột trong video.
    public var recordShowClicks: Bool { get { defaults.bool(forKey: Key.recordShowClicks) } set { defaults.set(newValue, forKey: Key.recordShowClicks) } }
    /// Đếm ngược 3 giây trước khi quay.
    public var recordCountdown: Bool { get { defaults.bool(forKey: Key.recordCountdown) } set { defaults.set(newValue, forKey: Key.recordCountdown) } }
    /// Chỉ 30 hoặc 60; giá trị khác coi như 30.
    public var recordFPS: Int {
        get { defaults.integer(forKey: Key.recordFPS) == 60 ? 60 : 30 }
        set { defaults.set(newValue == 60 ? 60 : 30, forKey: Key.recordFPS) }
    }
    public var lastToolbarMode: ToolbarMode {
        get { ToolbarMode(rawValue: defaults.string(forKey: Key.lastToolbarMode) ?? "") ?? .region }
        set { defaults.set(newValue.rawValue, forKey: Key.lastToolbarMode) }
    }

    /// Bóng đổ nhẹ cho mũi tên, khung, chữ.
    public var annotationShadow: Bool { get { defaults.bool(forKey: Key.annotationShadow) } set { defaults.set(newValue, forKey: Key.annotationShadow) } }

    /// Kiểu nét dùng lần cuối của một công cụ; chưa có hoặc dữ liệu hỏng thì dùng mặc định.
    public func style(for tool: EditorTool) -> AnnotationStyle {
        guard let data = defaults.data(forKey: Key.style(tool)),
              let style = try? JSONDecoder().decode(AnnotationStyle.self, from: data) else { return tool.defaultStyle }
        return style
    }

    public func setStyle(_ style: AnnotationStyle, for tool: EditorTool) {
        defaults.set(try? JSONEncoder().encode(style), forKey: Key.style(tool))
    }

    /// Đã hiện hướng dẫn tắt phím chụp của macOS ở lần chạy đầu.
    public var shortcutGuideShown: Bool { get { defaults.bool(forKey: Key.shortcutGuideShown) } set { defaults.set(newValue, forKey: Key.shortcutGuideShown) } }

    public var hasCompletedOnboarding: Bool { get { defaults.bool(forKey: Key.onboarding) } set { defaults.set(newValue, forKey: Key.onboarding) } }
}
