# Chụp — Đợt A: Chồng thẻ, vị trí hiển thị, cửa sổ Cài đặt

- Ngày: 2026-10-29
- Trạng thái: Đã duyệt thiết kế trong buổi trao đổi
- Liên quan: [Giai đoạn 1](2026-10-28-chup-phase1-capture-core-design.md) (thay mục 4.6 "Overlay ảnh thu nhỏ" và gộp Nhiệm vụ 16 "Cài đặt"), [Giai đoạn 2](2026-10-29-chup-phase2-editor-design.md)
- Đợt B (nhận chữ + dịch) làm sau, có spec riêng, mở đầu Giai đoạn 3.

## 1. Mục tiêu

- Chụp liên tiếp không còn một cột thẻ dài: các thẻ **xếp chồng** như bộ bài, bấm vào thì xoè ra để xem, chọn, sửa.
- Người dùng tự chọn **vị trí hiển thị** (Dock mỗi người đặt một chỗ).
- Mở trình chỉnh sửa bằng **icon bút chì ở góc trên-phải** của thẻ, không phải bấm vào ảnh.
- Có **cửa sổ Cài đặt**, trong đó bật/tắt được tự động lưu file.

Ràng buộc bảo mật của Giai đoạn 1 giữ nguyên: không thêm quyền, không entitlement mới, không mã mạng.

## 2. Trải nghiệm người dùng

### 2.1 Chồng thẻ (thu gọn)

- Mỗi lần chụp, thẻ mới nằm **trên cùng** của chồng tại vị trí đã chọn.
- Hiện ảnh mới nhất; tối đa **2 thẻ cũ lấp ló** phía sau, mỗi thẻ lệch 6 điểm về phía trong màn hình và thu nhỏ 4%.
- Có từ 2 thẻ trở lên thì góc trên-phải (phía trong màn hình) có **huy hiệu số lượng**.
- Rê chuột lên thẻ trên cùng:
  - **Bút chì** ở góc trên-phải để mở trình chỉnh sửa (chỉ hiện khi mục có trong lịch sử).
  - Nút **Copy**, **Lưu thành…** (hoặc **Lưu** khi tự động lưu đang tắt), **Hiện trong Finder** (khi đã có file), **Xoá**, **Đóng (×)**.
  - **Thanh cầm** (vạch ngang nhỏ) phía trên chồng để kéo đổi vị trí.
- Bấm vào thẻ trên cùng (chỗ không có nút) thì **xoè** khi có từ 2 thẻ; chỉ 1 thẻ thì không làm gì. Kéo ảnh ra ngoài thì thả file (như hiện nay).
- Bấm **huy hiệu số lượng** hoặc phần ló ra của các thẻ phía sau thì **xoè**.

### 2.2 Chồng thẻ xoè thành lưới

- Các thẻ xoè ra thành **lưới ô đều nhau** (176 × 124 điểm, ảnh thu vừa ô, ảnh dọc hay rất rộng đều thẳng hàng) ngay tại vị trí.
- **Số cột tự tính** (`StackGrid`): ít cột nhất để lưới không cao quá 60 % vùng hiển thị, tối đa 4 cột và không rộng quá 60 % vùng hiển thị. Ít ảnh thì vẫn là một cột.
- **Mới nhất ở góc gần mép màn hình**: vị trí phía dưới thì ảnh mới ở hàng dưới, phía trên thì ở hàng trên; vị trí bên phải thì ở cột phải.
- Nhiều ảnh quá khung thì cuộn; vừa xoè đã thấy phía có ảnh mới nhất.
- Mỗi thẻ có đủ nút như mục 2.1 khi rê chuột.
- Bấm ra ngoài, nhấn Esc, hoặc bấm nút "Thu gọn" ở đầu cột thì gập lại.
- Xoá hết thẻ thì chồng biến mất.

### 2.3 Giới hạn và tự ẩn

- Tối đa **20 thẻ** trong chồng; thẻ thứ 21 đẩy thẻ cũ nhất ra (ảnh vẫn còn trong Lịch sử).
- **Tự ẩn** cả chồng sau `overlayAutoHide`: 6 giây (mặc định), 15 giây, 60 giây, hoặc không tự ẩn. Rê chuột lên chồng hoặc đang xoè thì dừng đếm; rời chuột thì đếm lại từ đầu. Chụp ảnh mới thì đếm lại.
- Chồng đã ẩn thì danh sách thẻ được **xoá** (không giữ trạng thái ẩn). Mục menu **"Hiện ảnh vừa chụp"** dựng lại chồng từ tối đa 20 mục mới nhất trong Lịch sử của 24 giờ qua.

### 2.4 Vị trí hiển thị

- 6 vị trí: `topLeft`, `topCenter`, `topRight`, `bottomLeft` (mặc định), `bottomCenter`, `bottomRight`.
- Khung tính trong `NSScreen.visibleFrame` của màn hình có con trỏ lúc chụp, lề 16 điểm, nên không bị Dock hay thanh menu che, Dock ở cạnh nào cũng vậy.
- Đổi vị trí:
  - Trong Cài đặt: một hình màn hình thu nhỏ có 6 điểm bấm được.
  - Kéo thanh cầm: trong lúc kéo, chồng đi theo chuột; thả ra thì hít vào vị trí gần nhất (so tâm chồng với tâm 6 khung) trên màn hình đang thả, và lưu vào `Preferences`.

### 2.5 Cửa sổ Cài đặt

SwiftUI `Settings` scene, dạng nhiều tab:

| Tab | Mục | Khoá `Preferences` |
|---|---|---|
| Chung | Mở cùng máy (`SMAppService.mainApp`) | — (hệ thống giữ) |
| | Âm thanh chụp | `playSound` |
| | Đóng băng màn hình khi chọn vùng | `freezeScreen` |
| | Bóng đổ khi chụp cửa sổ | `windowShadow` |
| Lưu ảnh | Tự động lưu file | `autoSave` |
| | Thư mục lưu: hiện đường dẫn, nút "Đổi…" và "Về mặc định" | `saveFolderBookmark` |
| | Định dạng PNG / JPG | `format` |
| | Tự copy vào clipboard | `copyToClipboard` |
| Sau khi chụp | Hiện chồng thẻ / Mở trình chỉnh sửa / Không làm gì | `afterCapture` (mới, thay `openEditorAfterCapture`) |
| | Vị trí hiển thị (6 điểm) | `overlayPosition` (mới) |
| | Tự ẩn sau 6 giây / 15 giây / 1 phút / Không tự ẩn | `overlayAutoHide` (mới, giây; 0 = không tự ẩn) |
| Lịch sử | Giữ 7 / 30 / 90 ngày / Mãi mãi | `retention` |
| | Nút "Xoá toàn bộ lịch sử…" (hỏi lại trước khi xoá) | — |
| Trình chỉnh sửa | Bóng đổ cho nét vẽ | `annotationShadow` |

- Mở từ menu thanh trạng thái ("Cài đặt…", hiện phím ⌘,) và nút bánh răng ở cuối thanh công cụ của trình chỉnh sửa.
- `openEditorAfterCapture` cũ được đọc một lần để chuyển sang `afterCapture` (`true` → `editor`).
- **Tắt tự động lưu:** chụp xong ảnh chỉ vào clipboard (nếu bật) và Lịch sử. Thẻ hiện nút **Lưu**: ghi file vào thư mục lưu như khi tự lưu, rồi đổi nút thành "Hiện trong Finder". Không cần thì bấm **Xoá** (xoá khỏi Lịch sử) hoặc để thẻ tự ẩn.

## 3. Kiến trúc

| Thành phần | Nơi đặt | Trách nhiệm |
|---|---|---|
| `OverlayPosition` | ChupCore | 6 vị trí; `frame(for size:, in visible:, margin:)`; `nearest(to point:, size:, in visible:)`; hướng xoè (`expandsUpward`) |
| `OverlayStack<Item>` | ChupCore | Danh sách thẻ (mới nhất cuối), `push` có giới hạn 20, `remove(id)`, `top`, `count` |
| `AfterCaptureAction` | ChupCore | `stack`, `editor`, `nothing` |
| `Preferences` (mở rộng) | ChupCore | `afterCapture`, `overlayPosition`, `overlayAutoHide`; chuyển đổi từ `openEditorAfterCapture` |
| `QuickOverlayController` (viết lại) | Chup/QuickOverlay | **Một** `QuickOverlayPanel` chứa toàn bộ chồng; trạng thái `collapsed` / `expanded`; tự ẩn; kéo đổi vị trí; Esc gập lại |
| `StackView` | Chup/QuickOverlay | SwiftUI: chồng thu gọn (thẻ trên cùng + 2 thẻ ló + huy hiệu) và lưới xoè (`ScrollView` + `Grid`, bố cục theo `StackGrid` trong ChupCore) |
| `ThumbnailCardView` (sửa) | Chup/QuickOverlay | Bút chì góc trên-phải; nút Lưu khi tắt tự lưu; bỏ bấm-ảnh-để-sửa |
| `SettingsView` | Chup/Settings | Các tab ở mục 2.5 |
| `MenuBarController` (sửa) | Chup/App | Thêm "Hiện ảnh vừa chụp", "Cài đặt…" |

- Panel đổi kích thước theo trạng thái; khung panel luôn tính lại từ `OverlayPosition.frame` để không trôi khỏi màn hình.
- Theo dõi rê chuột bằng tracking area `.activeAlways` như hiện nay (`onHover` của SwiftUI không chạy trong panel không lấy focus).
- Bấm ra ngoài để gập: `NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown)` chỉ khi đang xoè; không cần quyền Trợ năng vì chỉ theo dõi sự kiện chuột.

## 4. Xử lý lỗi

| Tình huống | Xử lý |
|---|---|
| Màn hình lúc chụp đã bị rút ra khi hiện chồng | Dùng `NSScreen.main` |
| Thay đổi cấu hình màn hình khi chồng đang hiện | Tính lại khung theo vị trí đã chọn trên màn hình chính |
| "Lưu" trên thẻ thất bại (mất quyền thư mục) | Dải đỏ "Không lưu được file" + "Chọn thư mục khác" như hiện nay |
| "Hiện ảnh vừa chụp" khi Lịch sử trống | Mục menu bị mờ |
| `SMAppService` báo lỗi khi bật mở cùng máy | Hiện lỗi ngay dưới công tắc, công tắc trở về trạng thái thật |

## 5. Kiểm thử

### 5.1 Test đơn vị (ChupCore, viết test trước)

- `OverlayPosition.frame`: đủ 6 vị trí trên một `visibleFrame` có Dock bên trái (minX > 0) và Dock bên dưới (minY > 0); khung luôn nằm trọn trong `visibleFrame`.
- `OverlayPosition.nearest`: điểm gần mỗi góc trả đúng góc; điểm ở giữa mép dưới trả `bottomCenter`.
- `expandsUpward`: `bottom*` → true, `top*` → false.
- `OverlayStack`: push tới 21 thì còn 20, mất phần tử cũ nhất; `remove` giữa chồng giữ thứ tự.
- `Preferences`: mặc định (`stack`, `bottomLeft`, 6); lưu/đọc lại; chuyển `openEditorAfterCapture = true` thành `afterCapture = .editor`.

### 5.2 Tự kiểm thử trên app (bản Debug)

`CHUP_SELFTEST=stack` thêm 5 ảnh mẫu vào chồng (`CHUP_SELFTEST_STACK_COUNT=20` để thêm nhiều, xen ảnh dọc và ảnh rất rộng; `CHUP_SELFTEST_POSITION=bottomRight`… để thử vị trí mà không ghi vào Cài đặt); `CHUP_SELFTEST_STACK=expand` xoè ra; chụp lại màn hình bằng công cụ tự kiểm thử để so.

### 5.3 Nghiệm thu thủ công

- [ ] Chụp 5 lần liên tiếp: một chồng có huy hiệu "5", thấy 2 thẻ ló phía sau
- [ ] Bấm huy hiệu: xoè thành cột; Esc / bấm ra ngoài gập lại
- [ ] Bút chì mở trình chỉnh sửa; bấm vào thẻ thì xoè chồng, không mở trình chỉnh sửa
- [ ] Kéo thanh cầm sang góc trên-phải: hít vào đúng góc; lần chụp sau xuất hiện ở đó
- [ ] Dock đặt bên trái/phải/dưới: chồng không bị Dock che
- [ ] Tắt tự động lưu: chụp không tạo file; nút "Lưu" trên thẻ tạo file
- [ ] Mọi mục trong Cài đặt có tác dụng ngay, mở lại app vẫn giữ
- [ ] `./scripts/build-app.sh` in "verify-security: đạt"
