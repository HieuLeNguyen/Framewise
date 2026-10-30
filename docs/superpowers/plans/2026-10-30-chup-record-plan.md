# Kế hoạch triển khai — Đợt D: Quay video, thanh công cụ ⌘⇧5

- Spec: [`../specs/2026-10-30-chup-record-design.md`](../specs/2026-10-30-chup-record-design.md)
- Ngày: 2026-10-30
- Quy ước như các kế hoạch trước:
  - Mỗi nhiệm vụ một commit.
  - Logic thuần trong `ChupCore` làm TDD.
  - Nhiệm vụ có giao diện thì tự kiểm thử bằng bản Debug và chụp riêng cửa sổ của app. Chụp ngay sau khi hiện, vì người dùng có thể đang bấm chuột trên máy.

## Ghi chú kỹ thuật chung

- **Thư mục mới:** `Chup/Record/`, `Chup/Toolbar/`. XcodeGen tự gom nguồn theo thư mục.
- **API quay:**
  - `SCRecordingOutput` (macOS 15) ghi thẳng ra file.
  - Cấu hình bằng `SCRecordingOutputConfiguration`: `outputURL`, `outputFileType = .mp4`, `videoCodecType = .h264`.
  - Gắn vào `SCStream` bằng `addRecordingOutput`. Không cần tự ghép `AVAssetWriter`.
- **Bộ lọc:**
  - Dùng lại `CaptureEngine.regionFilter` (đợt C): loại trừ cả app Chụp, đối số `exceptingWindows` thêm cửa sổ vòng bấm.
  - Thêm biến thể nhận danh sách cửa sổ được giữ lại.
- **Kích thước:** `width/height` của `SCStreamConfiguration` = điểm × `scale`, làm tròn xuống số chẵn (hàm thuần trong ChupCore).
- **File tạm:** `FileManager.default.temporaryDirectory/Recordings/`. Ghi được trong sandbox.
- **Copy file:** `NSPasteboard.writeObjects([url as NSURL])`.
- **Không quyền Trợ năng:**
  - Vòng bấm dùng `NSEvent.addGlobalMonitorForEvents(.leftMouseDown, .rightMouseDown)`, cộng thêm local monitor cho cú bấm trong cửa sổ của chính Chụp.
  - ⌘⇧5 khi đang quay là phím Carbon đã đăng ký sẵn.
- **Bảo mật:** không thêm entitlement. AVFoundation, AVKit, ScreenCaptureKit, ImageIO đều là framework hệ thống; `verify-security` phải đạt.

## Nhiệm vụ D1 — Kiểm tra rủi ro (chặn các nhiệm vụ sau)

Bản Debug có sandbox, `CHUP_SELFTEST=record-probe`:

1. Mở một cửa sổ mẫu có hoạt ảnh: một ô màu chạy ngang, đổi vị trí 30 lần/giây.
   - Quay 3 giây đúng vùng cửa sổ đó, 30 fps, ra file tạm `.mp4`.
   - Cửa sổ mẫu được giữ lại qua `exceptingWindows`.
   - Đọc lại file bằng `AVURLAsset`: ghi log thời lượng, kích thước, codec, số khung ước tính.
2. Như trên, 60 fps, cả màn hình chính.
3. Bật `capturesAudio = true`, xem có lỗi quyền hoặc hộp thoại nào không.
4. Chuyển file vào thư mục lưu hiện tại bằng `FolderAccess.withAccess`.
5. Đưa URL file vào clipboard. Người dùng thử dán vào Finder và Slack, mình hỏi trước.

**Cổng quyết định:** mục nào hỏng thì dừng, báo người dùng kèm lỗi cụ thể và phương án.

**Commit:** `spike(record): quay vùng ra mp4 trong sandbox`

## Nhiệm vụ D2 — Lõi (TDD)

| Tệp | Nội dung |
|---|---|
| `ChupCore/Preferences.swift` | `recordAudio` (false), `recordShowClicks` (true), `recordCountdown` (true), `recordFPS` (30; chỉ nhận 30 hoặc 60), `lastToolbarMode: ToolbarMode` (`.region`). `enum ToolbarMode: String { case region, window, screen, recordRegion, recordScreen }`. |
| `ChupCore/FileNamer.swift` | `baseName(for:prefix: String = "Chụp", calendar:)`. |
| `ChupCore/DurationFormat.swift` | `static func string(_ seconds: Double) -> String`. |
| `ChupCore/GIFPlan.swift` | `struct GIFPlan { times: [Double]; size: CGSize; delay: Double }`, `init(duration:, range: ClosedRange<Double>?, source: CGSize, fps: 12, maxWidth: 800)`. |
| `ChupCore/RecordGeometry.swift` | `static func outputSize(points: CGSize, scale: CGFloat) -> (width: Int, height: Int)`, cả hai chiều chẵn, tối thiểu 2. |

**Test:** spec 5.1.

**Commit:** `feat(core): tuỳ chọn quay, tên file video, thời lượng, kế hoạch GIF`

## Nhiệm vụ D3 — Thanh công cụ ⌘⇧5

- `Chup/Toolbar/CaptureToolbar.swift`:
  - Panel nonactivating, `canBecomeKey = true` để nhận Esc và Return.
  - Mức `.statusBar`; đặt ở giữa dưới màn hình có con trỏ (cách đáy 24 điểm).
  - SwiftUI: 5 nút, gồm biểu tượng SF Symbols `crop`, `macwindow`, `desktopcomputer`, `video`, `rectangle.dashed.badge.record` và nhãn, chia nhóm bằng vạch ngăn.
  - Menu "Tuỳ chọn" có 4 mục bật/tắt và lựa chọn 30/60.
  - Nút dùng lần trước được tô.
  - Bấm ra ngoài: global monitor `leftMouseDown` → đóng.
- `onPick(ToolbarMode)`: lưu `lastToolbarMode`, đóng thanh, rồi
  - ba chế độ chụp → `CaptureCoordinator.start`;
  - hai chế độ quay → `RecordController.start` (D4; ở bước này chỉ ghi log).
- `HotkeyService.toolbar` (đã có ⌘⇧5) → mở thanh, hoặc dừng quay nếu đang quay (D4). Thanh đang mở thì nhấn lại sẽ đóng.
- Menu thanh trên: "Thanh công cụ chụp…" (nhãn ⇧⌘5).
- Debug: `CHUP_SELFTEST=toolbar` mở thanh, chụp riêng cửa sổ.

**Commit:** `feat(toolbar): thanh công cụ ⌘⇧5 gom chụp và quay`

## Nhiệm vụ D4 — Quay: chọn vùng, đếm ngược, viền, vòng bấm, dừng

- `Chup/Record/ScreenRecorder.swift`:
  - `start(display: CGDirectDisplayID, rect: CGRect?, fps: Int, audio: Bool, keep: [NSWindow]) async throws -> URL` (`rect == nil` là cả màn hình).
  - `stop() async throws -> URL`.
  - Delegate `SCStreamDelegate.didStopWithError` → `onFailure`.
- `Chup/Record/CountdownWindow.swift`: số 3‑2‑1 cỡ 96 điểm, nền vật liệu tròn; `run() async -> Bool` (false khi Esc).
- `Chup/Record/RecordingFrameWindow.swift`: viền đỏ 2 điểm, khung = vùng nới ra 3 điểm, `ignoresMouseEvents`.
- `Chup/Record/ClickRippleWindow.swift`:
  - Panel trong suốt bằng khung màn hình quay, `ignoresMouseEvents`.
  - Vẽ vòng 36 điểm bằng `CAShapeLayer`, hoạt ảnh mờ và nở trong 0,4 giây.
- `Chup/Record/RecordController.swift`:
  - Trạng thái `idle`, `preparing`, `recording(start: Date)`, `stopping`.
  - `start(.region | .screen)`:
    - Quay vùng dùng `CaptureCoordinator.selectRegion()` (đợt C), loại vùng < 32 điểm.
    - Đếm ngược nếu bật → `ScreenRecorder.start` → hiện viền và vòng bấm → báo `MenuBarController.setRecording(start:)`.
  - `stop()`:
    - Dừng → gỡ viền và vòng bấm → bỏ clip < 0,5 giây.
    - `VideoOutput.deliver(url)`, gồm chuyển file nếu `autoSave` và âm thanh.
    - `QuickOverlayController.show(video:)` (D5; ở bước này chỉ ghi log).
  - Đổi cấu hình màn hình → `stop()`.
  - `applicationShouldTerminate`: đang quay thì dừng và lưu trước.
- `MenuBarController.setRecording(_ start: Date?)`:
  - Đang quay: biểu tượng `stop.fill` đỏ kèm đồng hồ (`Timer` 1 giây, `DurationFormat`); bỏ `statusItem.menu`, bấm là gọi `onStopRecording`.
  - `nil`: trả lại như cũ.
- `Chup/Output/VideoOutput.swift`:
  - `deliver(_ tempURL:) async -> OutputResult` (đổi tên "Quay …", chuyển vào thư mục lưu).
  - `save(_:)`, `copyFile(_:)`.
  - `cleanUpTemporary()` khi thoát.
- Debug: `CHUP_SELFTEST=record` theo spec 5.2. Giả lập 2 cú bấm bằng `ClickRippleWindow.ripple(at:)`.

**Commit:** `feat(record): quay vùng/màn hình ra mp4, đếm ngược, viền, vòng bấm, dừng từ thanh menu`

## Nhiệm vụ D5 — Thẻ video trong chồng thẻ, Copy file, GIF

- `CardModel`: `video: VideoClip?` (`url`, `duration`), init từ khung đầu (`AVAssetImageGenerator`, 0,1 giây).
- `ThumbnailCardView`:
  - Nhãn thời lượng và ▶ khi là video.
  - Nút giữa: Copy · Lưu/Lưu thành… · GIF.
  - Góc: bút chì (cắt), Finder, Xoá, Đóng.
  - Không có nút Dịch.
- `QuickOverlayController.show(video:)`. Hành động:
  - Copy file.
  - Lưu: chuyển hoặc chép file.
  - GIF: `VideoExporter.exportGIF` vào thư mục lưu, tiến trình hiện trên thẻ, xong thì "Đã lưu GIF".
  - Xoá: xoá file.
  - Kéo thả: `NSItemProvider(contentsOf: url)`.
- `Chup/Record/VideoExporter.swift`:
  - `exportGIF(url:, range:, to:, progress:) async throws`, dùng `GIFPlan` + `AVAssetImageGenerator.images(for:)` (async, macOS 13+) + `CGImageDestination`. Ghi ngoài luồng chính.
  - Clip > 60 giây: hỏi trước (`NSAlert`).
- Debug: `CHUP_SELFTEST=record` thêm bước xuất GIF từ thẻ, ghi log số khung và kích thước GIF.

**Commit:** `feat(overlay): thẻ video, copy file, xuất GIF`

## Nhiệm vụ D6 — Cửa sổ xem lại và cắt

- `Chup/Record/TrimWindowController.swift`:
  - `NSWindow` cỡ 720×480 có thể đổi cỡ, `AVPlayerView` (`controlsStyle = .inline`).
  - Mở xong gọi `beginTrimming { result in … }`. Người dùng bấm "Trim" thì lấy `currentItem.reversePlaybackEndTime` / `forwardPlaybackEndTime` làm khoảng cắt; bấm "Cancel" thì giữ nguyên clip.
  - Thanh dưới riêng: Lưu MP4 · Lưu GIF · Huỷ, kèm tiến trình.
- `VideoExporter.exportMP4(url:, range:, to:)`: `AVAssetExportSession` preset `AVAssetExportPresetPassthrough`, lỗi thì thử `HighestQuality`. Tên file `… (cắt).mp4`.
- Bút chì trên thẻ video → mở cửa sổ (mỗi clip một cửa sổ, mở lại thì đưa lên trước).
- Lưu MP4 xong: thẻ trỏ tới file mới.
- Debug: `CHUP_SELFTEST=trim` theo spec 5.2.

**Commit:** `feat(record): cửa sổ xem lại, cắt đầu/đuôi, lưu MP4/GIF`

## Nhiệm vụ D7 — Cài đặt, nghiệm thu

- Tab Chung: nhóm "Quay video" với 4 mục như spec 2.1.
- Chạy toàn bộ test lõi; chạy lại tự kiểm thử `lens`, `translate`, `stack` để chắc không hỏng.
- Cập nhật spec theo những gì đã đổi khi làm.
- `./scripts/build-app.sh`: "verify-security: đạt", đúng 4 entitlement; chạy bản Release.
- Danh sách nghiệm thu thủ công spec 5.3 để người dùng thử.

**Commit:** `chore: nghiệm thu đợt D`
