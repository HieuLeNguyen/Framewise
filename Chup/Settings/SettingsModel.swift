import AppKit
import ChupCore
import ServiceManagement

/// Cầu nối Cài đặt ↔ Preferences: mỗi thay đổi ghi ngay vào UserDefaults.
@MainActor @Observable
final class SettingsModel {
    @ObservationIgnored private let prefs: Preferences
    @ObservationIgnored private let folders: FolderAccess
    @ObservationIgnored private let history: HistoryStore?

    var playSound: Bool { didSet { prefs.playSound = playSound } }
    var freezeScreen: Bool { didSet { prefs.freezeScreen = freezeScreen } }
    var windowShadow: Bool { didSet { prefs.windowShadow = windowShadow } }
    var autoSave: Bool { didSet { prefs.autoSave = autoSave } }
    var copyToClipboard: Bool { didSet { prefs.copyToClipboard = copyToClipboard } }
    var format: ImageFormat { didSet { prefs.format = format } }
    var afterCapture: AfterCaptureAction { didSet { prefs.afterCapture = afterCapture } }
    var overlayPosition: OverlayPosition { didSet { prefs.overlayPosition = overlayPosition } }
    var overlayAutoHide: Int { didSet { prefs.overlayAutoHide = overlayAutoHide } }
    var retention: RetentionPolicy { didSet { prefs.retention = retention; onRetentionChanged?() } }
    var annotationShadow: Bool { didSet { prefs.annotationShadow = annotationShadow } }
    var translateTarget: String { didSet { prefs.translateTarget = translateTarget } }
    var autoTranslate: Bool { didSet { prefs.autoTranslate = autoTranslate } }
    /// Ngôn ngữ đích chọn được: (mã, tên tiếng Việt), sắp theo tên.
    private(set) var targetLanguages: [(id: String, name: String)] = []

    private(set) var folderPath = ""
    private(set) var isCustomFolder = false
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var launchError: String?
    @ObservationIgnored var onRetentionChanged: (() -> Void)?

    init(prefs: Preferences, folders: FolderAccess, history: HistoryStore?) {
        self.prefs = prefs
        self.folders = folders
        self.history = history
        playSound = prefs.playSound
        freezeScreen = prefs.freezeScreen
        windowShadow = prefs.windowShadow
        autoSave = prefs.autoSave
        copyToClipboard = prefs.copyToClipboard
        format = prefs.format
        afterCapture = prefs.afterCapture
        overlayPosition = prefs.overlayPosition
        overlayAutoHide = prefs.overlayAutoHide
        retention = prefs.retention
        annotationShadow = prefs.annotationShadow
        translateTarget = prefs.translateTarget
        autoTranslate = prefs.autoTranslate
        refreshFolder()
    }

    /// Danh sách ngôn ngữ Translation hỗ trợ; biến thể vùng trùng tên chỉ giữ mã ngắn nhất.
    func loadLanguages() async {
        guard targetLanguages.isEmpty else { return }
        var byName: [String: String] = [:]
        for id in await Translator.supportedLanguageIDs() {
            let name = Translator.displayName(id)
            if let old = byName[name], old.count <= id.count { continue }
            byName[name] = id
        }
        if !byName.values.contains(translateTarget) { byName[Translator.displayName(translateTarget)] = translateTarget }
        let vi = Locale(identifier: "vi")
        targetLanguages = byName.map { (id: $0.value, name: $0.key) }
            .sorted { $0.name.compare($1.name, locale: vi) == .orderedAscending }
    }

    func refreshFolder() {
        folderPath = (folders.currentFolder().resolvingSymlinksInPath().path as NSString).abbreviatingWithTildeInPath
        isCustomFolder = folders.isUsingCustomFolder
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func chooseFolder() {
        folders.chooseFolder()
        refreshFolder()
    }

    func resetFolder() {
        folders.resetToDefault()
        refreshFolder()
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchError = nil
        } catch {
            launchError = "Không đổi được: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    var hasHistory: Bool { history != nil }

    /// Hỏi lại rồi xoá toàn bộ lịch sử (file đã lưu trong thư mục lưu giữ nguyên).
    func clearHistory() {
        guard let history else { return }
        let a = NSAlert()
        a.messageText = "Xoá toàn bộ lịch sử?"
        a.informativeText = "Ảnh gốc và nét vẽ trong lịch sử sẽ bị xoá. File đã lưu trong thư mục lưu không bị ảnh hưởng."
        a.alertStyle = .warning
        a.addButton(withTitle: "Xoá")
        a.addButton(withTitle: "Huỷ")
        guard a.runModal() == .alertFirstButtonReturn else { return }
        Task { try? await history.removeAll() }
    }
}
