<p align="center">
  <img src="Chup/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="160" alt="Icon Framewise">
</p>

<h1 align="center">Framewise</h1>

<p align="center">Ứng dụng chụp và quay màn hình cho macOS, chạy hoàn toàn offline, chỉ xin một quyền duy nhất là Ghi màn hình.</p>

---

## Tên gọi

**Framewise** ghép từ *frame* (khung hình) và *wise* (khéo, tinh). Tên nói đúng việc ứng dụng làm: chọn đúng khung, chụp gọn, ghép trang dài, dịch chữ ngay trong khung.

Trước đây dự án tên là **Chụp**. Tên nội bộ vẫn giữ nguyên để không mất dữ liệu và quyền đã cấp:

| Thành phần | Giá trị |
|---|---|
| Tên hiển thị, tên file `.app` | `Framewise` |
| Bundle id | `com.nguyenvanhieu.Chup` |
| Target, thư mục mã nguồn | `Chup`, `ChupCore`, `ChupCoreTests` |
| Project | `Chup.xcodeproj` (sinh từ `project.yml` bằng XcodeGen) |

Đổi bundle id sẽ làm macOS coi đây là ứng dụng khác: phải cấp lại quyền Ghi màn hình, mất cài đặt, thư mục lưu đã chọn và lịch sử chụp.

## Logo

<p>
  <img src="Chup/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png" width="128" alt="Icon 512 px">
  <img src="Chup/Resources/Assets.xcassets/AppIcon.appiconset/icon_32x32@2x.png" width="64" alt="Icon 64 px">
  <img src="Chup/Resources/Assets.xcassets/AppIcon.appiconset/icon_32x32.png" width="32" alt="Icon 32 px">
  <img src="Chup/Resources/Assets.xcassets/AppIcon.appiconset/icon_16x16.png" width="16" alt="Icon 16 px">
</p>

- **Hình:** chữ **F** tạo từ hai thanh vát cong xếp chồng, gợi hai khung hình trượt lên nhau như lúc ghép ảnh cuộn.
- **Màu:** chữ đen `#111114` trên nền trắng chuyển rất nhẹ xuống xám `#ECEDF1`, viền mảnh và bóng đổ mềm. Khi người dùng đặt kiểu biểu tượng Tối, macOS tự đảo thành chữ trắng trên nền đen.
- **Khuôn:** theo lưới icon macOS: canvas 1024 px, thân bo góc 824 px đặt cách lề 100 px, bán kính góc khoảng 185 px. Chữ F cao 52% thân icon và nằm giữa.
- **Cỡ:** đủ 10 ảnh từ 16 px đến 1024 px trong `Chup/Resources/Assets.xcassets/AppIcon.appiconset`. Ở cỡ 16 px chữ F vẫn đọc được.
- **Nguồn gốc:** chọn phương án FW-5 trong 32 phương án do ChatGPT vẽ cho 4 tên đề xuất (Framewise, Kadra, Snapwell, Glint). Chữ F được vẽ lại riêng ở độ phân giải cao rồi dựng vào khuôn macOS.
- **Thanh menu** vẫn dùng SF Symbol `camera.viewfinder`.

## Tính năng

### Chụp

| Thao tác | Phím tắt |
|---|---|
| Chụp vùng | ⌘⇧4 |
| Chụp toàn màn hình | ⌘⇧3 |
| Chụp cửa sổ | từ menu, có tuỳ chọn giữ bóng đổ |
| Chụp trang dài | từ menu hoặc thanh công cụ |
| Dịch trên màn hình | ⌘⇧2 |
| Thanh công cụ gom mọi kiểu chụp và quay | ⌘⇧5 |

- Không bao giờ kèm con trỏ chuột, luôn loại mọi cửa sổ của Framewise khỏi ảnh.
- Tuỳ chọn **đóng băng màn hình** khi chọn vùng để bắt đúng khoảnh khắc của video hay animation.
- Ảnh chụp ở độ phân giải pixel thật của màn hình.

### Sau khi chụp

- **Chồng thẻ** ở góc màn hình: các ảnh liên tiếp xếp chồng như bộ bài, bấm vào để xoè ra thành lưới. Chọn được vị trí hiển thị và thời gian tự ẩn.
- Từ thẻ: copy, kéo thả sang ứng dụng khác, lưu, mở trình chỉnh sửa (icon bút chì), dịch.
- Tự copy vào clipboard, tự lưu file PNG hoặc JPG. Thư mục mặc định `~/Pictures/Screenshots`, đổi được sang thư mục khác.
- **Lịch sử** ảnh đã chụp, chọn được thời gian giữ.

### Trình chỉnh sửa

- Mũi tên, đường thẳng, khung chữ nhật, hình elip, bút vẽ, bút dạ quang, chữ, số đánh thứ tự.
- **Che thông tin** nhạy cảm.
- Cắt, xoay, lật ảnh.
- Nét vẽ được lưu riêng nên mở lại vẫn sửa được từng nét. Hoàn tác và làm lại tới 100 bước.

### Dịch chữ

- Nhận chữ bằng Vision và dịch bằng Translation của macOS, tất cả chạy trên máy.
- **Dịch trong ảnh:** bản dịch đè đúng chỗ chữ gốc, là một lớp trong trình chỉnh sửa nên bật tắt được để so, sửa được từng đoạn, copy được chữ gốc hoặc chữ đã dịch.
- **Dịch trên màn hình (⌘⇧2):** kéo qua vùng có chữ, bản dịch hiện ngay tại chỗ, không lưu ảnh. Rê chuột hoặc giữ ⌥ để xem chữ gốc.
- **Ghim khung dịch:** khung đứng yên, chữ trong khung đổi thì tự dịch lại, chuột bấm xuyên qua xuống ứng dụng bên dưới. Hợp khi chơi game hay dùng phần mềm tiếng nước ngoài.
- Tuỳ chọn tự dịch sau khi chụp, chọn ngôn ngữ đích (mặc định tiếng Việt).

### Chụp trang dài

- Chọn vùng, rồi **người dùng tự cuộn**. Framewise quan sát vùng đó và ghép các khung thành một ảnh dài, có xem trước trực tiếp.
- Nhận ra thanh dính (header, thanh tab) để không lặp lại trong ảnh. Không ghép nhầm các đoạn nội dung na ná nhau; báo khi cuộn ngược lên chỗ cũ.
- Ảnh dài đi qua đúng đường của ảnh thường: chồng thẻ, clipboard, lịch sử, trình chỉnh sửa, dịch.

### Quay màn hình

- Quay một vùng hoặc cả màn hình ra MP4 (H.264).
- Tuỳ chọn âm thanh hệ thống, hiện cú bấm chuột, đếm ngược 3 giây, chọn số khung hình/giây.
- Đang quay: thanh menu hiện ô vuông đỏ kèm đồng hồ, bấm là dừng.
- Cửa sổ xem lại: cắt đầu, cắt đuôi, lưu MP4 hoặc xuất GIF.

## Cam kết bảo mật

- **Không có mã mạng.** Không có entitlement `network.*`, không dùng `URLSession`, `Network.framework` hay socket.
- **App Sandbox** bật, đúng 4 entitlement: sandbox, đọc ghi thư mục Pictures, đọc ghi thư mục người dùng chọn, bookmark thư mục.
- **Hardened Runtime** bật.
- **Quyền macOS duy nhất là Ghi màn hình.** Không Trợ năng, không theo dõi bàn phím, không micro, không camera.
- **Không thư viện bên thứ ba**, chỉ framework hệ thống.
- `scripts/verify-security.sh` chạy sau mỗi lần build và báo lỗi nếu vi phạm bất kỳ điều nào ở trên.

## Yêu cầu

- macOS 15 trở lên.
- Xcode có Swift 6 và [XcodeGen](https://github.com/yonaskolb/XcodeGen).

## Build và cài đặt

Build bản Release, ký và kiểm tra bảo mật:

```bash
./scripts/build-app.sh
```

Script ký theo mã SHA-1 của chứng chỉ Apple Development vì keychain có nhiều chứng chỉ trùng tên. Ký cố định một chứng chỉ thì macOS không hỏi lại quyền Ghi màn hình sau mỗi lần build. Đổi chứng chỉ bằng biến môi trường:

```bash
CHUP_SIGN_ID=<SHA-1 của chứng chỉ> ./scripts/build-app.sh
```

Cài vào Applications:

```bash
rm -rf /Applications/Framewise.app && cp -R build/Framewise.app /Applications/
```

Lần đầu mở, cấp quyền tại **Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Ghi màn hình**, rồi mở lại Framewise. Để dùng ⌘⇧3, ⌘⇧4, ⌘⇧5, tắt các phím chụp màn hình của macOS: **Cài đặt hệ thống → Bàn phím → Phím tắt bàn phím… → Ảnh màn hình**, bỏ chọn cả 5 ô. Framewise tự hiện hướng dẫn này ở lần chạy đầu (có nút mở thẳng trang Bàn phím, không tự đổi cài đặt hệ thống); mở lại ở menu → **Phím tắt không ăn?…** hoặc **Cài đặt → Chung**.

## Kiểm thử

```bash
./scripts/test.sh
```

Chạy kiểm thử đơn vị của `ChupCore`. `./scripts/build-debug-test.sh` build bản Debug có ký vào `build/Debug-test` để tự kiểm thử.

## Cấu trúc mã nguồn

| Thư mục | Nội dung |
|---|---|
| `Chup/` | Ứng dụng: `App`, `Capture`, `Selection`, `QuickOverlay`, `Editor`, `Translate`, `Lens`, `Scroll`, `Record`, `Toolbar`, `Hotkeys`, `Settings`, `Output` |
| `ChupCore/` | Framework logic thuần, không phụ thuộc giao diện: chú thích, ghép ảnh cuộn, lịch sử, mã hoá ảnh, kế hoạch GIF, bố cục chồng thẻ |
| `ChupCoreTests/` | Kiểm thử đơn vị cho `ChupCore` |
| `scripts/` | Build, ký, kiểm thử, kiểm tra bảo mật |
| `docs/superpowers/` | Spec và kế hoạch của từng đợt phát triển |

## Dữ liệu

- Ảnh và video lưu vào `~/Pictures/Screenshots` hoặc thư mục đã chọn trong Cài đặt.
- Lịch sử nằm trong sandbox: `~/Library/Containers/com.nguyenvanhieu.Chup/Data/Library/Application Support/History`.

© 2026 Nguyễn Văn Hiếu
