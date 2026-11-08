import Foundation

/// Phím chụp màn hình mặc định của macOS trùng với phím của Framewise.
/// macOS giữ các phím này trước: Framewise vẫn đăng ký được (không báo lỗi) nhưng không bao giờ nhận được,
/// và app sandbox không đọc được cài đặt phím tắt của hệ thống, nên chỉ hướng dẫn người dùng tự tắt.
public enum SystemShortcuts {
    public struct Entry: Hashable, Sendable {
        /// Tên mục trong Cài đặt hệ thống → Bàn phím → Phím tắt bàn phím… → Ảnh màn hình.
        public let systemTitle: String
        public let keys: String
        /// Việc Framewise làm với phím này; nil = Framewise không dùng nhưng nên tắt cùng để khỏi bấm nhầm.
        public let framewiseUse: String?
        public let combo: KeyCombo?
    }

    public static let screenshot: [Entry] = [
        Entry(systemTitle: "Lưu ảnh màn hình thành tệp", keys: "⇧⌘3", framewiseUse: "Chụp toàn màn hình", combo: .fullScreen),
        Entry(systemTitle: "Sao chép ảnh màn hình vào bộ nhớ tạm", keys: "⌃⇧⌘3", framewiseUse: nil, combo: nil),
        Entry(systemTitle: "Lưu ảnh của vùng đã chọn thành tệp", keys: "⇧⌘4", framewiseUse: "Chụp vùng", combo: .region),
        Entry(systemTitle: "Sao chép ảnh của vùng đã chọn vào bộ nhớ tạm", keys: "⌃⇧⌘4", framewiseUse: nil, combo: nil),
        Entry(systemTitle: "Tùy chọn chụp ảnh màn hình và ghi", keys: "⇧⌘5", framewiseUse: "Thanh công cụ chụp, quay video", combo: .toolbar),
    ]

    /// Trang Bàn phím trong Cài đặt hệ thống (macOS 13+). Chỉ mở trang, không đổi gì.
    public static let keyboardSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!

    /// Các bước tắt, theo đúng tên mục trên macOS 15.
    public static let steps: [String] = [
        "Mở Cài đặt hệ thống → Bàn phím.",
        "Bấm nút Phím tắt bàn phím…, chọn Ảnh màn hình ở cột trái.",
        "Bỏ chọn các ô ⇧⌘3, ⌃⇧⌘3, ⇧⌘4, ⌃⇧⌘4 và ⇧⌘5, rồi bấm Xong.",
        "Bấm thử ⇧⌘4: khung chọn vùng của Framewise hiện ra là xong. Chưa được thì thoát và mở lại Framewise.",
    ]
}
