# Kế hoạch triển khai — Đợt A: Chồng thẻ, vị trí hiển thị, Cài đặt

- Spec: [`../specs/2026-10-29-chup-overlay-stack-settings-design.md`](../specs/2026-10-29-chup-overlay-stack-settings-design.md)
- Ngày: 2026-10-29
- Thay Nhiệm vụ 13 (overlay) và Nhiệm vụ 16 (Cài đặt) của kế hoạch Giai đoạn 1.
- Quy ước như các kế hoạch trước: mỗi nhiệm vụ một commit; logic thuần trong `ChupCore` làm TDD.

## Nhiệm vụ A1 — Lõi: vị trí, chồng thẻ, cài đặt (TDD)

`ChupCore/OverlayPosition.swift`

```swift
public enum OverlayPosition: String, CaseIterable, Sendable {
    case topLeft, topCenter, topRight, bottomLeft, bottomCenter, bottomRight
    public var expandsUpward: Bool                       // bottom* → true
    public var isLeading: Bool, isTrailing: Bool          // để đặt huy hiệu/lệch thẻ về phía trong màn hình
    /// Khung kích thước `size` đặt theo vị trí trong `visible` (toạ độ Cocoa, gốc dưới-trái), lề `margin`.
    public func frame(for size: CGSize, in visible: CGRect, margin: CGFloat = 16) -> CGRect
    /// Vị trí có tâm khung gần `center` nhất.
    public static func nearest(to center: CGPoint, size: CGSize, in visible: CGRect, margin: CGFloat = 16) -> OverlayPosition
}
```

`ChupCore/OverlayStack.swift`: `struct OverlayStack<Item: Identifiable>` với `items` (cũ → mới), `limit` (20), `push` (đẩy bỏ cũ nhất khi vượt), `remove(id:)`, `top`, `count`, `isEmpty`, `removeAll()`.

`ChupCore/Preferences.swift`: `AfterCaptureAction { stack, editor, nothing }`; `afterCapture` (mặc định `stack`, đọc `openEditorAfterCapture = true` cũ thành `editor`), `overlayPosition` (mặc định `bottomLeft`), `overlayAutoHide: Int` giây (mặc định 6; 0 = không tự ẩn).

**Test:** như mục 5.1 của spec.

**Commit:** `feat(core): vị trí hiển thị, chồng thẻ, tuỳ chọn sau khi chụp`

## Nhiệm vụ A2 — Chồng thẻ một panel: thu gọn, xoè, kéo đổi vị trí

- `QuickOverlayController` viết lại: một `QuickOverlayPanel`; `OverlayStack<CardModel>`; trạng thái `isExpanded`; `show(image:item:result:)` đẩy thẻ, thu gọn, hiện panel, đếm lại tự ẩn.
- `StackView` (SwiftUI): thu gọn = thẻ trên cùng + tối đa 2 thẻ ló (lệch 6 điểm, thu 4%) + huy hiệu số lượng + thanh cầm khi rê chuột; xoè = `ScrollView` cột thẻ, nút "Thu gọn".
- `ThumbnailCardView`: bút chì góc trên-phải → `edit`; bỏ `onTapGesture` mở trình chỉnh sửa; nút "Lưu" thay "Lưu thành…" khi `autoSave` tắt và chưa có file.
- Kích thước panel tính từ nội dung; khung đặt bằng `OverlayPosition.frame` trên màn hình có con trỏ lúc chụp.
- Kéo thanh cầm: `NSView` riêng nhận `mouseDragged` di chuyển panel; `mouseUp` → `nearest` → lưu `prefs.overlayPosition` → đặt lại khung có hoạt ảnh.
- Tự ẩn theo `prefs.overlayAutoHide`, dừng khi rê chuột/đang xoè.
- Đang xoè: Esc (panel nhận phím khi xoè) hoặc bấm ra ngoài (`NSEvent.addGlobalMonitorForEvents(.leftMouseDown)`) → thu gọn.
- `showRecent(from history:)` dựng chồng từ tối đa 20 mục 24 giờ qua (đọc ảnh thu nhỏ trong lịch sử).
- Tự kiểm thử (Debug): `CHUP_SELFTEST=stack` (5 ảnh mẫu), `CHUP_SELFTEST_STACK=expand`.

**Commit:** `feat(overlay): chồng thẻ xoè được, bút chì sửa ảnh, kéo đổi vị trí`

## Nhiệm vụ A3 — Cửa sổ Cài đặt và menu

- `Chup/Settings/SettingsView.swift`: `TabView` 5 tab như mục 2.5 của spec. Bộ chọn vị trí là hình màn hình thu nhỏ có 6 điểm. "Mở cùng máy" dùng `SMAppService.mainApp.register()/unregister()`, hiện lỗi dưới công tắc.
- `SettingsModel` (`@Observable`, `@MainActor`) bọc `Preferences` + `FolderAccess` + `HistoryStore` (xoá toàn bộ lịch sử có hộp thoại xác nhận).
- `ChupApp`: `Settings { SettingsView(model:) }`; mở bằng `NSApp.sendAction(Selector(("showSettingsWindow:")), …)` sau `NSApp.activate()`.
- Menu: "Hiện ảnh vừa chụp", "Cài đặt…" (⌘,). Trình chỉnh sửa: nút bánh răng cuối thanh công cụ.

**Commit:** `feat(settings): cửa sổ Cài đặt, mục menu Hiện ảnh vừa chụp`

## Nhiệm vụ A4 — Nối vào app, lưu khi tắt tự lưu

- `AppDelegate`: `afterCapture` → chồng thẻ / trình chỉnh sửa / không làm gì.
- Thẻ "Lưu" (khi tắt tự lưu): `OutputService.saveFile` → cập nhật `fileURL` của thẻ + `history.setExportedURL`.
- Gỡ `openEditorAfterCapture` khỏi chỗ dùng (giữ khoá để chuyển đổi).

**Commit:** `feat(app): sau khi chụp theo Cài đặt; lưu từ thẻ khi tắt tự lưu`

## Nhiệm vụ A5 — Tự kiểm thử, nghiệm thu

Chạy danh sách 5.3 của spec bằng tự kiểm thử ở những mục làm được; build Release qua `verify-security`.
