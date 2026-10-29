# Chụp — Giai đoạn 1: Lõi chụp màn hình

- Ngày: 2026-10-28
- Trạng thái: Đã duyệt thiết kế, chờ lập kế hoạch triển khai
- Thay thế: CleanShot X (bản không chính chủ, đã bị gỡ khỏi máy vì lý do bảo mật)

## 1. Mục tiêu

Một ứng dụng chụp màn hình macOS do chính chủ viết, chạy hoàn toàn offline, xin ít quyền nhất có thể, đủ tốt để thay CleanShot X cho nhu cầu chụp hằng ngày.

### Lộ trình 4 giai đoạn

Mỗi giai đoạn có spec, kế hoạch và kiểm thử riêng. Tài liệu này chỉ mô tả **Giai đoạn 1**.

| Giai đoạn | Nội dung |
|---|---|
| **1. Lõi chụp** | Chụp vùng / cửa sổ / toàn màn hình, phím tắt, overlay ảnh thu nhỏ, clipboard + lưu file, lịch sử |
| 2. Trình chỉnh sửa | Mũi tên, khung, chữ, đánh số, che thông tin, cắt và xoay ([spec](2026-10-29-chup-phase2-editor-design.md)) |
| 3. Công cụ phụ | Chụp cuộn dọc/ngang, OCR bằng Vision (offline), ghim ảnh nổi, thước đo pixel và lấy màu, chụp lại vùng trước |
| 4. Quay màn hình | MP4 / GIF, âm thanh hệ thống và micro, hiện thao tác chuột và phím |

### Ngoài phạm vi Giai đoạn 1

Chú thích, OCR, ghim ảnh, chụp cuộn, quay màn hình, tuỳ biến phím tắt tự do, chọn vùng trải qua nhiều màn hình, đồng bộ hay chia sẻ dưới mọi hình thức.

## 2. Ràng buộc bảo mật (bắt buộc, áp dụng cho mọi giai đoạn)

1. **Không có mã mạng.** Không khai báo `com.apple.security.network.client` hay `com.apple.security.network.server`. Không dùng `URLSession`, `Network.framework` hay socket.
2. **App Sandbox bật.** Entitlements chỉ gồm:
   - `com.apple.security.app-sandbox` = true
   - `com.apple.security.assets.pictures.read-write` = true (thư mục mặc định `~/Pictures/Screenshots`)
   - `com.apple.security.files.user-selected.read-write` = true (thư mục do người dùng chọn)
   - `com.apple.security.files.bookmarks.app-scope` = true (giữ quyền thư mục đã chọn qua các lần mở app bằng security-scoped bookmark)
3. **Hardened Runtime bật**, không dùng `disable-library-validation`, `allow-jit`, `allow-unsigned-executable-memory`.
4. **Quyền macOS duy nhất là Ghi màn hình.** Không Trợ năng, không Theo dõi bàn phím, không micro, không camera.
5. **Không thư viện bên thứ ba.** Chỉ dùng framework hệ thống: AppKit, SwiftUI, ScreenCaptureKit, Carbon (phím tắt), UniformTypeIdentifiers, ImageIO.
6. **Ký bằng chứng chỉ Apple Development cố định** (team `438RLR53H4`), chọn theo mã SHA-1 vì trong keychain có nhiều chứng chỉ trùng tên. Nhờ vậy quyền Ghi màn hình không bị macOS hỏi lại sau mỗi lần build.
7. **`scripts/verify-security.sh`** chạy sau mỗi lần build và trả mã lỗi khác 0 khi:
   - entitlements có bất kỳ khoá `network.*` nào, hoặc thiếu `app-sandbox`
   - bản build không bật hardened runtime (`codesign -d --verbose` không có cờ `runtime`)
   - entitlements có khoá nào ngoài 4 khoá ở mục 2.2
   - `otool -L` cho thấy app liên kết tới thư viện ngoài `/System/Library/`, `/usr/lib/` và framework nội bộ `@rpath/ChupCore.framework`
8. Ảnh xuất ra không chứa vị trí địa lý hay thông tin thiết bị. File PNG/JPG được ghi từ `CGImage` qua ImageIO, không kèm metadata EXIF/GPS.

## 3. Nền tảng và công cụ

- Ngôn ngữ: Swift 6, SwiftUI cho Cài đặt / Lịch sử / Hướng dẫn, AppKit cho cửa sổ phủ và panel.
- Hệ điều hành tối thiểu: macOS 15.0.
- Dự án sinh từ `project.yml` bằng XcodeGen. Không commit file `.xcodeproj`.
- Vị trí: `~/ios-projects-lab/Chup`. Tên app: **Chụp**. Bundle id: `com.nguyenvanhieu.Chup`.
- Dạng app: chỉ có biểu tượng trên thanh menu (`LSUIElement` = true), không có biểu tượng ở Dock.

## 4. Hành vi

### 4.1 Phím tắt

| Phím | Hành động |
|---|---|
| ⌘⇧3 | Chụp toàn bộ **màn hình đang chứa con trỏ chuột** |
| ⌘⇧4 | Chọn vùng. Bấm Space để chuyển sang chọn cửa sổ, Esc để huỷ. |
| ⌘⇧5 | Mở thanh công cụ: Vùng / Cửa sổ / Toàn màn hình, hẹn giờ Tắt / 3 giây / 10 giây |

- Đăng ký bằng `RegisterEventHotKey` của Carbon. API này không cần quyền Trợ năng và chỉ nhận đúng các tổ hợp đã đăng ký.
- macOS mặc định giữ ⌘⇧3/4/5. App không sửa cấu hình hệ thống, vì làm vậy phải ra ngoài sandbox. Thay vào đó, màn hình Hướng dẫn chỉ người dùng tắt mục *Screenshots* trong System Settings → Keyboard → Keyboard Shortcuts, sau đó có bước **"Bấm ⌘⇧4 để thử"**: app nhận được sự kiện thì bước này đạt.
- Menu trên thanh menu cũng có đủ ba lệnh chụp, để vẫn chụp được khi phím tắt chưa dùng được.

### 4.2 Chọn vùng (⌘⇧4)

1. **Mặc định (sống):** không chụp trước; video và animation vẫn chạy trong lúc chọn. **Tuỳ chọn "Đóng băng màn hình"** (`freezeScreen`, mặc định tắt): chụp ngay toàn bộ các màn hình bằng `SCScreenshotManager` ở độ phân giải pixel thật ("ảnh đóng băng"). Mọi lần chụp đều không kèm con trỏ và loại trừ toàn bộ ứng dụng Chụp (`excludingApplications`), nên lớp phủ không lọt vào ảnh.
2. Trên mỗi `NSScreen` mở một cửa sổ không viền, phủ toàn màn hình ở mức `.screenSaver`, làm tối nhẹ bằng Core Animation (chế độ sống thì trong suốt; chế độ đóng băng thì hiện ảnh đóng băng). Di chuột chỉ cập nhật layer, không vẽ lại cả màn hình. Mọi cửa sổ của Chụp bị loại khỏi ảnh theo `windowNumber`, và chụp sau khi gỡ lớp phủ 80 ms.
3. Người dùng kéo để chọn vùng. Vùng chọn **giới hạn trong màn hình nơi bắt đầu kéo**. Trong lúc kéo, hiện kích thước theo pixel. (Kính lúp đã bỏ theo yêu cầu người dùng, 2026-10-29.)
4. Thả chuột: chế độ sống thì chụp màn hình đó ngay lúc này rồi cắt; chế độ đóng băng thì cắt vùng từ ảnh đóng băng (đổi toạ độ điểm sang pixel theo `backingScaleFactor` của màn hình đó) rồi chuyển sang bước Xuất ảnh (4.5).
5. Vùng chọn nhỏ hơn 4 điểm ở một chiều được coi là một cú bấm: không chụp và đóng lớp phủ (theo yêu cầu người dùng, 2026-10-29).
6. Esc hoặc chuột phải: huỷ, đóng mọi lớp phủ.
7. Đổi cấu hình màn hình trong lúc chọn (nhận `didChangeScreenParametersNotification`): huỷ lượt chụp.

### 4.3 Chọn cửa sổ (Space trong khi chọn vùng, hoặc từ thanh ⌘⇧5)

- Lấy danh sách cửa sổ từ `SCShareableContent`, chỉ giữ cửa sổ đang hiện, có `windowLayer == 0`, không thuộc app Chụp, bỏ qua Desktop và thanh menu.
- Rê chuột lên cửa sổ nào thì cửa sổ đó sáng viền. Bấm chuột để chụp cửa sổ đó bằng `SCContentFilter(desktopIndependentWindow:)`. Ảnh có nền trong suốt; bóng đổ bật hay tắt tuỳ cấu hình (mặc định bật).

### 4.4 Toàn màn hình (⌘⇧3)

Chụp màn hình đang chứa con trỏ chuột, không cần lớp phủ, rồi chuyển sang bước Xuất ảnh.

### 4.5 Xuất ảnh

Mỗi ảnh vừa chụp được xử lý theo thứ tự sau:
1. **Clipboard:** ghi vào `NSPasteboard.general` cả dạng PNG lẫn TIFF.
2. **File:** ghi vào thư mục lưu trên hàng đợi nền. Định dạng PNG (mặc định) hoặc JPG chất lượng 0,9. Tên file dạng `Chụp 2026-10-28 lúc 23.41.05.png`; nếu trùng tên thì thêm hậu tố ` (2)`, ` (3)`…
3. **Lịch sử:** thêm một mục vào lịch sử.
4. **Overlay:** hiện ảnh thu nhỏ ở góc màn hình (4.6).
5. **Âm thanh:** phát tiếng chụp của hệ thống nếu đang bật (mặc định bật).

Không ghi được file thì ảnh vẫn nằm trong clipboard và lịch sử, còn overlay hiện lỗi kèm nút "Chọn thư mục khác".

### 4.6 Overlay ảnh thu nhỏ

- Là một `NSPanel` không lấy focus, mức `.floating`, đặt ở góc dưới bên trái của màn hình đang chứa con trỏ.
- Hiện tối đa 5 ảnh xếp chồng; ảnh mới nhất nằm dưới cùng.
- Các nút: Copy, Lưu thành…, Hiện trong Finder, Xoá (xoá cả file lẫn mục lịch sử), Đóng. Nút "Chú thích" để dành cho Giai đoạn 2.
- Kéo ảnh thu nhỏ ra ngoài sẽ thả đúng file đã lưu. Nếu chưa lưu được file thì thả ảnh trong bộ nhớ.
- Tự ẩn sau 6 giây. Đưa chuột vào overlay thì dừng đếm giờ.

### 4.7 Lịch sử

- Lưu trong container của app: `Application Support/History/<uuid>.png`, ảnh thu nhỏ rộng 320 px, chỉ mục `index.json` gồm id, thời điểm, kích thước, đường dẫn file đã xuất nếu có.
- Bản lưu trong lịch sử là bản riêng, tách khỏi file trong thư mục lưu. Người dùng xoá file trong Finder thì lịch sử vẫn còn.
- Cửa sổ Lịch sử (mở từ menu): lưới ảnh thu nhỏ, bấm đúp để copy lại, có menu chuột phải Copy / Lưu thành… / Xoá, và nút "Xoá toàn bộ lịch sử".
- Thời gian giữ: 7 / **30 (mặc định)** / 90 ngày / Mãi mãi. Mục quá hạn được dọn lúc mở app và mỗi 24 giờ.

### 4.8 Cài đặt

Lưu bằng `UserDefaults`:

| Mục | Mặc định |
|---|---|
| Thư mục lưu | `~/Pictures/Screenshots` (tự tạo nếu chưa có) |
| Định dạng | PNG |
| Tự lưu file | Bật |
| Copy vào clipboard | Bật |
| Bóng đổ khi chụp cửa sổ | Bật |
| Âm thanh chụp | Bật |
| Thời gian giữ lịch sử | 30 ngày |
| Mở cùng máy | Tắt (bật bằng `SMAppService.mainApp`) |

### 4.9 Hướng dẫn lần đầu

Hiện khi mở app lần đầu, hoặc khi phát hiện chưa có quyền Ghi màn hình (dựa vào `CGPreflightScreenCaptureAccess`):
1. Cấp quyền Ghi màn hình: nút gọi `CGRequestScreenCaptureAccess` và nút mở thẳng mục Privacy & Security → Screen & System Audio Recording.
2. Tắt phím chụp của macOS: hướng dẫn kèm hình minh hoạ, rồi bước "Bấm ⌘⇧4 để thử".
3. Chọn thư mục lưu (có thể bỏ qua để dùng mặc định).

## 5. Kiến trúc

| Khối | Nhiệm vụ | Phụ thuộc |
|---|---|---|
| `App` (`ChupApp`, `AppDelegate`, `MenuBarController`) | Khởi động, menu trên thanh menu, nối các khối với nhau | Mọi khối |
| `CaptureCoordinator` | Điều phối một lượt chụp từ đầu đến cuối; đảm bảo mỗi lúc chỉ có một lượt | Capture, Selection, Output, History, QuickOverlay |
| `HotkeyService` | Đăng ký / huỷ phím tắt Carbon và báo sự kiện qua closure | Carbon |
| `CaptureEngine` | `snapshotAllDisplays()`, `captureDisplay(id)`, `captureWindow(id, shadow)` | ScreenCaptureKit |
| `WindowCatalog` | Danh sách và khung các cửa sổ có thể chụp | ScreenCaptureKit |
| `Geometry` | Hàm thuần: đổi toạ độ điểm ↔ pixel, cắt vùng, chuẩn hoá hình chữ nhật | — |
| `SelectionOverlay` | Các cửa sổ phủ, xử lý chuột/phím, tô sáng cửa sổ | Geometry, WindowCatalog |
| `CaptureToolbar` | Thanh ⌘⇧5 và hẹn giờ | — |
| `OutputService` | Ghi clipboard, mã hoá PNG/JPG, ghi file | FileNamer, FolderAccess |
| `FileNamer` | Hàm thuần: tạo tên file từ thời điểm và xử lý trùng tên | — |
| `FolderAccess` | Thư mục lưu, security-scoped bookmark | — |
| `HistoryStore` | Thêm / xoá / liệt kê / dọn mục quá hạn; đọc ghi `index.json` | FileManager |
| `QuickOverlay` | Panel ảnh thu nhỏ, hàng đợi, kéo-thả | Output, History |
| `Preferences` | Bọc `UserDefaults` có kiểu rõ ràng | — |
| `Onboarding` | Màn hình hướng dẫn (SwiftUI) | Preferences, HotkeyService |

Các khối thuần logic (`Geometry`, `FileNamer`, `ImageEncoder`, `HistoryStore`, `Preferences`, `KeyCombo`) nằm trong framework `ChupCore`, không phụ thuộc AppKit, để kiểm thử đơn vị không cần chạy app.

Cấu trúc thư mục:

```
Chup/
├── project.yml
├── ChupCore/       (framework thuần logic)
├── Chup/
│   ├── App/  Hotkeys/  Capture/  Selection/  QuickOverlay/
│   ├── Output/  History/  Settings/  Onboarding/
│   ├── Resources/  (Assets.xcassets, Info.plist)
│   └── Chup.entitlements
├── ChupTests/
├── scripts/  (build-app.sh, verify-security.sh)
├── docs/superpowers/specs/
└── README.md
```

## 6. Xử lý lỗi

| Tình huống | Cách xử lý |
|---|---|
| Chưa có quyền Ghi màn hình | Không chụp; mở màn hình Hướng dẫn ở bước 1 |
| Đăng ký phím tắt thất bại | Ghi trạng thái vào menu ("Phím tắt chưa hoạt động") kèm lệnh mở Hướng dẫn bước 2 |
| ScreenCaptureKit báo lỗi | Đóng lớp phủ và hiện thông báo một dòng; không làm sập app |
| Không ghi được file | Như 4.5: giữ trong clipboard và lịch sử, overlay báo lỗi |
| Bookmark thư mục hết hạn hoặc thư mục bị xoá | Quay về thư mục mặc định và báo cho người dùng |
| `index.json` lịch sử hỏng | Đổi tên thành `index.corrupt-<thời điểm>.json`, tạo chỉ mục mới từ các file PNG còn lại |
| Bấm phím chụp khi đang có một lượt chụp | Bỏ qua lần bấm mới |

## 7. Kiểm thử

**Kiểm thử đơn vị** (`ChupTests`, không cần quyền màn hình):
- `Geometry`: chuyển đổi toạ độ ở tỉ lệ 1x và 2x, màn hình phụ có gốc toạ độ âm, kéo ngược chiều, vùng tràn ra ngoài mép.
- `FileNamer`: định dạng tên file và hậu tố khi trùng tên.
- `HistoryStore`: thêm, xoá, dọn mục quá hạn với đồng hồ giả, khôi phục khi `index.json` hỏng (dùng thư mục tạm).
- `Preferences`: giá trị mặc định, đọc và ghi.
- `HotkeyService`: mã hoá tổ hợp phím sang mã Carbon.

**Kiểm thử bảo mật:** `scripts/verify-security.sh` chạy tự động ở cuối `build-app.sh` theo các điều kiện ở mục 2.7.

**Kiểm tra thủ công** trước khi coi giai đoạn 1 là xong:
- [ ] ⌘⇧3, ⌘⇧4, ⌘⇧5 hoạt động sau khi tắt phím chụp của macOS
- [ ] Chọn vùng trên màn hình Retina, ảnh ra đúng kích thước pixel
- [ ] Space để chọn cửa sổ; ảnh có bóng đổ và nền trong suốt
- [ ] Esc huỷ; chuột phải huỷ
- [ ] Hai màn hình: chọn vùng và chụp toàn màn hình trên màn hình phụ
- [ ] Kéo ảnh thu nhỏ vào Finder, Zalo, Xcode
- [ ] Hẹn giờ 3 giây và 10 giây
- [ ] Thư mục lưu bị xoá hoặc không ghi được: ảnh vẫn ở clipboard và lịch sử
- [ ] Lịch sử: copy lại, xoá, xoá toàn bộ
- [ ] Build lại app nhưng không bị hỏi lại quyền Ghi màn hình
- [ ] LuLu không ghi nhận kết nối mạng nào từ Chụp

## 8. Tiêu chí hoàn thành

- Mọi mục kiểm tra thủ công ở mục 7 đạt.
- Kiểm thử đơn vị và `verify-security.sh` đều đạt.
- Chủ máy dùng Chụp thay CleanShot X cho nhu cầu chụp hằng ngày trong một tuần mà không cần quay lại CleanShot.
