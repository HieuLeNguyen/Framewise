import Foundation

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
    }
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.format: ImageFormat.png.rawValue, Key.autoSave: true, Key.copyToClipboard: true,
            Key.windowShadow: true, Key.playSound: true, Key.retention: RetentionPolicy.days30.rawValue,
            Key.onboarding: false, Key.freezeScreen: false,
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
    public var hasCompletedOnboarding: Bool { get { defaults.bool(forKey: Key.onboarding) } set { defaults.set(newValue, forKey: Key.onboarding) } }
}
