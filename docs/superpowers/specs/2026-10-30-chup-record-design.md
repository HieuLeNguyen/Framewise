# Chụp — Đợt D: Quay video, thanh công cụ ⌘⇧5

- Ngày: 2026-10-30
- Trạng thái: Đã duyệt thiết kế trong buổi trao đổi
- Liên quan: [Đợt A — chồng thẻ](2026-10-29-chup-overlay-stack-settings-design.md), [Đợt C — dịch trên màn hình](2026-10-30-chup-live-translate-design.md)
- Đợt sau (không thuộc spec này): E — chụp trang dài.

## 1. Mục tiêu

Phục vụ nhu cầu chính: **clip ngắn demo lỗi gửi team** và **ảnh động GIF** để dán vào tài liệu, PR, chat.

- **⌘⇧5** mở thanh công cụ gom mọi kiểu chụp và quay.
- **Quay một vùng** hoặc **quay cả màn hình** ra file `.mp4` (H.264). Có tuỳ chọn hiện cú bấm chuột và âm thanh hệ thống.
- Quay xong: clip vào **chồng thẻ** để copy, kéo thả, lưu hoặc xuất **GIF** ngay.
- **Cắt đầu/đuôi** clip trong cửa sổ xem lại, rồi lưu MP4 hoặc GIF.

Ràng buộc giữ nguyên:
- Không thêm entitlement (vẫn đúng 4), không mã mạng.
- Quyền duy nhất vẫn là Ghi màn hình. **Không ghi micro, không webcam** (cần thêm quyền).
- Chỉ dùng framework hệ thống: ScreenCaptureKit, AVFoundation, AVKit, ImageIO.

## 2. Trải nghiệm người dùng

### 2.1 Thanh công cụ ⌘⇧5

Nhấn ⌘⇧5 (hoặc menu "Thanh công cụ chụp…") thì hiện một thanh nổi ở **giữa, phía dưới màn hình có con trỏ**, cách đáy vùng hiển thị 24 điểm:

```
[ Vùng | Cửa sổ | Màn hình ] │ [ Quay vùng | Quay màn hình ] │ Tuỳ chọn ▾  ✕
```

- Mỗi nút gồm biểu tượng và nhãn. Bấm một nút thì thanh ẩn và **bắt đầu ngay**:
  - Ba nút chụp làm như ⌘⇧4, chụp cửa sổ, ⌘⇧3.
  - Hai nút quay xem mục 2.2.
- Nút dùng lần trước được tô sẵn (`lastToolbarMode`). Nhấn Return thì chạy nút đó.
- Esc, ✕ hoặc bấm ra ngoài thanh thì đóng.
- **Tuỳ chọn ▾** (menu) áp dụng cho quay, lưu trong `Preferences`:

| Mục | Khoá | Mặc định |
|---|---|---|
| Âm thanh hệ thống | `recordAudio` | Tắt |
| Hiện cú bấm chuột | `recordShowClicks` | Bật |
| Đếm ngược 3 giây | `recordCountdown` | Bật |
| 30 / 60 khung hình/giây | `recordFPS` | 30 |

- Vật liệu nền theo giao diện Sáng/Tối của máy (giống thanh công cụ của khung dịch).

### 2.2 Quay

1. **Quay vùng:** hiện lớp chọn vùng như ⌘⇧4 (chỉ vùng, Space không đổi sang chọn cửa sổ). Vùng nhỏ hơn 32×32 điểm thì coi như huỷ.
   **Quay màn hình:** quay màn hình đang có con trỏ.
2. **Đếm ngược** (nếu bật): số 3‑2‑1 lớn ở giữa vùng quay, mỗi số 1 giây. Esc trong lúc đếm thì huỷ.
3. **Đang quay:**
   - **Viền đỏ** 2 điểm bao quanh vùng quay, nằm **ngoài** vùng nên không lọt vào video. Quay màn hình thì không có viền.
   - **Biểu tượng trên thanh menu** đổi thành ô vuông đỏ kèm đồng hồ `0:12`. Bấm vào thì **dừng**.
   - Nhấn **⌘⇧5** lần nữa cũng **dừng** (không mở thanh công cụ khi đang quay).
   - **Cú bấm chuột** (nếu bật): vòng tròn đỏ đường kính 36 điểm tại chỗ bấm, mờ dần trong 0,4 giây. Vòng này **có** trong video.
   - Con trỏ chuột có trong video.
   - Âm thanh hệ thống (nếu bật) có trong video; âm thanh của chính Chụp thì không.
4. **Dừng:** đóng file, viền đỏ biến mất, biểu tượng thanh menu trở lại như cũ. Phát âm thanh chụp nếu `playSound` bật.

Trong lúc quay, ⌘⇧2/3/4 vẫn chụp ảnh như thường. Chỉ một lượt quay tại một thời điểm.

### 2.3 File video

- Định dạng `.mp4`, H.264, độ phân giải pixel thật của vùng quay. AAC nếu có âm thanh.
- Tên: `Quay 2026-10-30 lúc 10.12.33.mp4`, cùng kiểu với ảnh, không trùng tên.
- Lúc quay, file nằm trong thư mục tạm của container. Khi dừng:
  - `autoSave` bật: chuyển vào thư mục lưu hiện tại.
  - `autoSave` tắt: giữ ở thư mục tạm, thẻ hiện nút "Lưu" như ảnh.
- File tạm của các clip đã đóng thẻ mà chưa lưu bị xoá khi thoát app.

### 2.4 Thẻ video trong chồng thẻ

- Ảnh thu nhỏ là khung hình đầu tiên. Góc dưới-phải có nhãn thời lượng (`0:12`), giữa thẻ có biểu tượng ▶ mờ.
- Rê chuột lên thẻ hiện các nút:
  - **Copy:** đưa *file* `.mp4` vào clipboard, dán được vào Slack, Jira, Finder.
  - **Lưu** (khi chưa có file) hoặc **Lưu thành…**
  - **GIF:** xuất GIF của cả clip vào thư mục lưu, rồi "Đã lưu GIF" kèm Hiện trong Finder.
  - Ở các góc: **bút chì** (mở cửa sổ xem lại để cắt), Hiện trong Finder, Xoá, Đóng.
- Kéo thả thẻ ra ngoài: thả file `.mp4`.
- Thẻ video không có nút Dịch.

### 2.5 Cửa sổ xem lại và cắt

Mở bằng bút chì trên thẻ video:

- Cửa sổ thường, tiêu đề là tên file. Bên trong là trình phát `AVPlayerView` (phát, tua) và **thanh cắt** kiểu QuickTime (`beginTrimming`): kéo hai đầu vàng để bỏ đoạn đầu và đuôi.
- Thanh dưới có ba nút:
  - **Lưu MP4:** xuất đoạn đã cắt thành file mới `… (cắt).mp4` trong thư mục lưu, thẻ trỏ tới file mới.
  - **Lưu GIF:** xuất đoạn đã cắt thành `.gif`.
  - **Huỷ:** đóng cửa sổ.
- Trong lúc xuất: thanh tiến trình. Huỷ được.
- File gốc không bị ghi đè.

### 2.6 GIF

- 12 khung hình/giây; rộng tối đa 800 px, giữ tỉ lệ; lặp vô hạn.
- Clip dài hơn 60 giây thì hỏi trước ("GIF sẽ rất nặng. Vẫn tạo?").
- Tạo ngoài luồng chính, có tiến trình trên thẻ hoặc trong cửa sổ cắt.

### 2.7 Menu thanh trên

- Thêm mục "Thanh công cụ chụp…" (nhãn ⇧⌘5).
- Khi đang quay, biểu tượng là ô vuông đỏ kèm đồng hồ. Bấm vào thì **dừng luôn**, không mở menu. Menu trở lại bình thường sau khi dừng.

## 3. Kiến trúc

### 3.1 Luồng

```
⌘⇧5 ─▶ CaptureToolbar ─┬─ chụp: CaptureCoordinator.start(mode)   (đã có)
                        └─ quay: RecordController.start(.region | .screen)
                               ├─ SelectionController (chỉ vùng)  [quay vùng]
                               ├─ CountdownWindow
                               ├─ ScreenRecorder (SCStream + SCRecordingOutput → .mp4 tạm)
                               ├─ RecordingFrameWindow (viền đỏ, ngoài vùng)
                               ├─ ClickRippleWindow (vòng bấm, có trong video)
                               └─ dừng ─▶ VideoOutput (chuyển file, tên) ─▶ QuickOverlay (thẻ video)
Thẻ video ─▶ bút chì ─▶ TrimWindow (AVPlayerView) ─▶ VideoExporter (MP4 cắt / GIF)
```

### 3.2 Thành phần

| Thành phần | Nơi đặt | Trách nhiệm |
|---|---|---|
| `RecordOptions` + khoá `Preferences` | ChupCore | `recordAudio`, `recordShowClicks`, `recordCountdown`, `recordFPS` (30/60), `lastToolbarMode`. |
| `FileNamer.baseName(for:prefix:)` | ChupCore | Tiền tố "Quay" cho video; mặc định vẫn "Chụp". |
| `GIFPlan` | ChupCore | Từ thời lượng, kích thước nguồn, khoảng cắt ra danh sách thời điểm lấy khung (12 fps) và kích thước đích (≤ 800 px, chẵn). |
| `DurationFormat` | ChupCore | `0:07`, `1:05`, `1:02:03`. |
| `ScreenRecorder` | Chup/Record | `start(display:, rect:, options:, excluding:, including:) async throws -> URL`, `stop() async throws -> URL`. Dùng `SCStream` + `SCRecordingOutput` (macOS 15), `sourceRect`, `minimumFrameInterval`, `showsCursor = true`, `capturesAudio`, `excludesCurrentProcessAudio = true`. Bộ lọc loại trừ app Chụp, **trừ** cửa sổ vòng bấm. |
| `RecordController` | Chup/Record | Điều phối: chọn vùng, đếm ngược, bắt đầu/dừng, viền đỏ, vòng bấm, đồng hồ trên thanh menu, chuyển file, đưa thẻ vào chồng. Lỗi thì hiện cảnh báo. |
| `CountdownWindow` | Chup/Record | Panel trong suốt, số lớn 3‑2‑1. |
| `RecordingFrameWindow` | Chup/Record | Viền đỏ quanh vùng (bỏ qua chuột). |
| `ClickRippleWindow` | Chup/Record | Panel trong suốt phủ màn hình quay, bỏ qua chuột. Nghe `leftMouseDown`/`rightMouseDown` toàn cục (không cần quyền Trợ năng) và vẽ vòng mờ dần. |
| `CaptureToolbar` | Chup/Toolbar | Panel SwiftUI ⌘⇧5, menu tuỳ chọn. |
| `VideoOutput` | Chup/Output | Chuyển file tạm vào thư mục lưu (`FolderAccess.withAccess`), copy file vào clipboard, xoá file tạm khi thoát. |
| `VideoExporter` | Chup/Record | `exportMP4(asset:, range:, to:)` bằng `AVAssetExportSession` (passthrough khi được); `exportGIF(asset:, range:, to:, progress:)` bằng `AVAssetImageGenerator` + `CGImageDestination` (`UTType.gif`). Huỷ được. |
| `TrimWindowController` | Chup/Record | Cửa sổ `AVPlayerView` + `beginTrimming`, nút Lưu MP4 / Lưu GIF / Huỷ, tiến trình. |
| `CardModel` (sửa) | Chup/QuickOverlay | Thêm `video: VideoClip?` (`url`, `duration`); ảnh thẻ là khung đầu. |
| `ThumbnailCardView` (sửa) | Chup/QuickOverlay | Nhãn thời lượng, ▶, các nút riêng cho video. |
| `QuickOverlayController` (sửa) | Chup/QuickOverlay | `show(video:)`, hành động Copy file / Lưu / GIF / cắt. |
| `HotkeyService`, `MenuBarController`, `AppDelegate` (sửa) | Chup | ⌘⇧5 mở thanh hoặc dừng quay; trạng thái đang quay trên thanh menu. |
| `SettingsView` (sửa) | Chup/Settings | Tab Chung: nhóm "Quay video" với 4 tuỳ chọn như mục 2.1. |

### 3.3 Toạ độ và hiệu năng

- Vùng quay dùng `RegionCapture.displayRect` (điểm, gốc trên-trái màn hình) như đợt C. Kích thước đầu ra = điểm × `scale`, làm tròn xuống số chẵn (H.264 cần chiều chẵn).
- 30 fps mặc định. Quay 1080p 30 fps mục tiêu CPU < 25 % trên Apple Silicon (bộ mã hoá phần cứng).

## 4. Xử lý lỗi

| Tình huống | Xử lý |
|---|---|
| Chưa có quyền Ghi màn hình | Như ⌘⇧4 hiện tại |
| `SCStream` dừng vì lỗi giữa chừng | Giữ phần đã ghi nếu file hợp lệ, đưa vào thẻ; báo "Quay bị dừng: …" |
| Không ghi được file tạm / không chuyển được vào thư mục lưu | Thẻ hiện lỗi như ảnh ("Không lưu được file", nút Chọn thư mục khác); file tạm giữ lại |
| Đổi cấu hình màn hình khi đang quay | Dừng quay, giữ phần đã ghi |
| Xuất MP4/GIF lỗi | Cảnh báo kèm lý do; không xoá gì |
| Thoát app khi đang quay | Dừng và lưu trước khi thoát |
| Clip < 0,5 giây | Bỏ, không tạo thẻ |

## 5. Kiểm thử

### 5.0 Kiểm tra rủi ro trước (nhiệm vụ đầu tiên)

Trong bản Debug có sandbox:
- `SCRecordingOutput` ghi được `.mp4` vào thư mục tạm của container. Thử vùng nhỏ và cả màn hình, 30 và 60 fps.
- `sourceRect` cắt đúng vùng. Loại trừ app nhưng **giữ** được cửa sổ vòng bấm (`exceptingWindows`).
- `capturesAudio` không đòi thêm quyền hoặc entitlement.
- Chuyển file vào thư mục người dùng chọn (bookmark) và vào Pictures được.
- `NSPasteboard` với URL file `.mp4` dán được vào Finder và Slack.

Nếu một mục không làm được: dừng và báo người dùng trước khi làm tiếp.

### 5.1 Test đơn vị (ChupCore, viết test trước)

- `FileNamer.baseName(for:prefix:)`: "Quay …", mặc định vẫn "Chụp …".
- `DurationFormat`: 0 → `0:00`; 7,4 → `0:07`; 65 → `1:05`; 3723 → `1:02:03`.
- `GIFPlan`:
  - Clip 2 giây → 24 khung, cách nhau 1/12 giây.
  - Có khoảng cắt thì chỉ lấy trong khoảng.
  - Nguồn 2880×1800 → 800×500; nguồn nhỏ hơn 800 px giữ nguyên; kích thước luôn chẵn.
- `Preferences`: mặc định và lưu/đọc lại 5 khoá mới.
- Kích thước đầu ra quay: số chẵn, đúng tỉ lệ `scale`.

### 5.2 Tự kiểm thử trên app (bản Debug)

- `CHUP_SELFTEST=record`: quay 3 giây một vùng chứa cửa sổ mẫu có hoạt ảnh. Có giả lập 2 cú bấm (vẽ vòng trực tiếp). Ghi log đường dẫn, thời lượng, kích thước (đọc lại bằng `AVURLAsset`). Thẻ video vào chồng.
- `CHUP_SELFTEST=toolbar`: mở thanh ⌘⇧5 để chụp lại.
- `CHUP_SELFTEST=trim`: mở cửa sổ cắt với clip vừa quay, đặt khoảng 0,5–2,5 giây, xuất GIF; ghi log số khung và kích thước.

### 5.3 Nghiệm thu thủ công

- [ ] ⌘⇧5 mở thanh; các nút chụp chạy như phím tắt cũ
- [ ] Quay vùng 10 giây có bấm chuột: video có vòng bấm và con trỏ, không có viền đỏ
- [ ] Quay màn hình 60 fps, mượt
- [ ] Bật âm thanh hệ thống, phát nhạc: video có tiếng
- [ ] Dừng bằng biểu tượng thanh menu và bằng ⌘⇧5
- [ ] Copy thẻ video rồi dán vào Slack / Finder: ra file `.mp4`
- [ ] Kéo thẻ ra Finder: ra file `.mp4`
- [ ] GIF từ thẻ: file nhẹ, mở được trong trình duyệt
- [ ] Cắt đầu/đuôi rồi Lưu MP4 và Lưu GIF: đúng đoạn
- [ ] Tắt tự lưu: thẻ có "Lưu"; thoát app thì file tạm bị xoá
- [ ] `./scripts/build-app.sh` in "verify-security: đạt", vẫn đúng 4 entitlement

## 6. Ngoài phạm vi

- Ghi micro, webcam, hiện phím bấm.
- Video trong cửa sổ lịch sử.
- Tạm dừng/tiếp tục khi đang quay; vẽ chú thích lên video.
- Quay một cửa sổ riêng (theo cửa sổ khi nó di chuyển).
- Chỉnh tốc độ, nén thêm, xuất WebM.
