# Kế hoạch triển khai — Đợt C: Dịch trực tiếp trên màn hình

- Spec: [`../specs/2026-10-30-chup-live-translate-design.md`](../specs/2026-10-30-chup-live-translate-design.md)
- Ngày: 2026-10-30
- Quy ước như các kế hoạch trước:
  - Mỗi nhiệm vụ một commit.
  - Logic thuần trong `ChupCore` làm TDD: viết test đỏ → code xanh → commit.
  - Nhiệm vụ có giao diện thì tự kiểm thử bằng bản Debug và chụp cửa sổ để xem (công cụ `winshot` lớp 3 cho panel nổi).

## Ghi chú kỹ thuật chung

- **Thư mục mới `Chup/Lens/`**; thêm vào `project.yml` (XcodeGen) nếu nguồn không tự gom theo thư mục.
- **`TranslationHost` chỉ chạy một lô một lúc** (`Failure.busy`). Khung dịch có `TranslationHost` riêng, gắn trong `LensWindow`, không dùng chung với trình chỉnh sửa.
- **Dùng lại từ đợt B, không viết lại:** `TextRecognizer`, `Translator.detectLanguage/sameLanguage/displayName`, `TextBlockGrouper`, `TextFit`, `TranslationLayout.expanded`, `BackgroundSampler`, `BitmapSnapshot`, hàm vẽ khối dịch của `AnnotationRenderer`.
  - Nếu cần, tách phần "nhận chữ → gộp đoạn → đoán ngôn ngữ → dịch → lấy màu" của `TranslateController.run` thành một hàm dùng chung. Hành vi trình chỉnh sửa giữ nguyên: 131 test cũ và tự kiểm thử `CHUP_SELFTEST=translate` phải còn đạt.
- **Toạ độ:**
  - Khối tính theo pixel ảnh vùng, gốc trên-trái.
  - `LensView` lật trục (`isFlipped = true`) và chia cho `scale` của màn hình.
  - Khung cửa sổ = `pixelRect / scale` đổi sang toạ độ Cocoa của `target.frame`.
- **Không quyền Trợ năng:**
  - ⌥ đọc bằng `NSEvent.modifierFlags`.
  - Vị trí chuột đọc bằng `NSEvent.mouseLocation`.
  - Bấm ra ngoài bắt bằng `NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown)`. Theo dõi chuột toàn cục không cần quyền; phím thì cần, nên không dùng cho phím.
- **Bảo mật:** không thêm entitlement, không mã mạng, ảnh vùng không ghi ra đĩa (kể cả bản Debug, trừ ảnh chụp cửa sổ khi tự kiểm thử).

## Nhiệm vụ C1 — Kiểm tra rủi ro (chặn các nhiệm vụ sau)

Bản Debug có sandbox, `CHUP_SELFTEST=lens-probe`:

1. Mở một `NSPanel` không kích hoạt (`.nonactivatingPanel`, mức `.statusBar`, `canJoinAllSpaces` + `fullScreenAuxiliary`), trong suốt, chứa view của một `TranslationHost` mới.
2. Dịch "Unsaved changes" sang một ngôn ngữ **chưa tải gói** (ví dụ `en → ko`, hỏi người dùng trước khi chọn cặp) để xem hộp thoại tải có hiện từ panel này không. Ghi log trạng thái.
3. `SCScreenshotManager.captureImage` với `SCStreamConfiguration.sourceRect` = một vùng 400×200 điểm trên panel. Lưu ảnh vào thư mục tạm của container để xem panel có bị loại trừ không.
4. Người dùng mở một app toàn màn hình rồi gọi probe: chụp màn hình xem panel còn nổi không.

**Cổng quyết định:**
- Hộp thoại tải không hiện từ panel: dùng phương án dự phòng của spec 5.0 (cửa sổ thường "Tải gói ngôn ngữ"), ghi lại vào spec.
- `sourceRect` hoặc loại trừ cửa sổ không chạy: dừng, báo người dùng.
- Người dùng tự bấm "Tải" hoặc "Huỷ" trong hộp thoại của macOS; mình không bấm thay.

**Commit:** `spike(lens): dịch trong panel nổi, chụp vùng nhỏ`

## Nhiệm vụ C2 — Lõi (TDD)

| Tệp | Nội dung |
|---|---|
| `ChupCore/KeyCombo.swift` | `public static let lens = KeyCombo(keyCode: 0x13, modifiers: cmdShift) // ⌘⇧2` |
| `ChupCore/ChangeDetector.swift` | `struct ChangeDetector { init(threshold: Double = 0.02); mutating func feed(_ snap: BitmapSnapshot) -> Change }`, `enum Change { case same, changed, settled }`. Thu ảnh về 32×32 thang xám (trung bình khối), so trung bình chênh lệch tuyệt đối / 255. `settled` = lần đầu giống lần trước sau một chuỗi `changed`. |
| `ChupCore/BackgroundSampler.swift` | `static func isUniform(_ rect: CGRect, in snap: BitmapSnapshot, tolerance: UInt8 = 12) -> Bool`: lấy mẫu lưới bước 2 px trong `rect` (đã kẹp vào ảnh), so với trung vị. `rect` rỗng sau khi kẹp → `false`. |
| `ChupCore/TextBlocks.swift` | `TranslationLayout.expandedDown(_ rect:, text:, lineHeight:, others: [CGRect], snap: BitmapSnapshot, background: RGBA) -> CGRect`. Cỡ chữ vừa ≥ 0,75 × `lineHeight` → giữ nguyên. Không thì tăng chiều cao theo bước 0,5 × `lineHeight`, mỗi bước kiểm tra dải mới `isUniform` và gần màu `background`. Dừng khi chữ vừa ở 0,75 × `lineHeight`, khi chạm khối khác (chừa 4 px) hoặc khi chạm mép ảnh. |
| `ChupCore/LensSelection.swift` | `struct LensSelection { var indices: Set<Int>; mutating func begin(_ i: Int); extend(to: Int); select(_ i: Int); clear() }` |
| `ChupCore/TranslationCache.swift` | `struct TranslationCache { init(limit: Int = 200); subscript(source: String?, target: String, text: String) -> String? { get set } }`, LRU. |

**Test:** đúng các mục ở spec 5.1. Ảnh mẫu tạo bằng `CGContext` trong test như đợt B.

**Commit:** `feat(core): phát hiện thay đổi, giãn khối xuống, chọn khối, bộ đệm dịch`

## Nhiệm vụ C3 — Phím ⌘⇧2, menu, chọn vùng chỉ-vùng

- `HotkeyService.Action.lens = 4` → `KeyCombo.lens`. Phím đăng ký lỗi thì cảnh báo trên menu như các phím khác (đã có cơ chế `hotkeysFailed`).
- `SelectionController.run(..., allowsWindowMode: Bool = true)`: `false` thì Space không đổi sang chế độ cửa sổ.
- `CaptureCoordinator`:
  - Thêm `func selectRegion() async throws -> (DisplayTarget, CGRect, CGImage)?`, dùng lại phần đầu của `select` (đóng băng hoặc chụp sau khi thả).
  - Vùng < 8×8 điểm → `nil`.
  - Dùng chung cờ `isCapturing`.
- `MenuBarController`: mục "Dịch trên màn hình" (nhãn ⇧⌘2) dưới "Chụp toàn màn hình"; `onLens`.
- `AppDelegate`: `.lens` / menu → `lensController.start()`. Bước này `LensController` mới chỉ in log vùng đã chọn.

**Tự kiểm thử:** log `selection result` với vùng chọn; Space không đổi chế độ.

**Commit:** `feat(lens): phím ⌘⇧2 và mục menu Dịch trên màn hình`

## Nhiệm vụ C4 — Khung dịch: pipeline, cửa sổ, vẽ khối, thanh công cụ

- `Chup/Lens/LensBlock.swift`: `struct LensBlock { rect, original, translated, background: RGBA, foreground: CGColor, fontSize }`.
- `Chup/Lens/LensPipeline.swift`: `@MainActor final class LensPipeline`.
  - `init(host: TranslationHost, cache: TranslationCache)`.
  - `func run(_ image: CGImage, target: Locale.Language, progress: (Phase) -> Void) async throws -> Result`.
  - `Result = .blocks([LensBlock], source: String) | .message(String)`.
  - Thứ tự xử lý:
    1. Nhận chữ.
    2. Gộp đoạn.
    3. Đoán ngôn ngữ; đã là ngôn ngữ đích → `.message`.
    4. Tra bộ đệm, chỉ dịch các đoạn chưa có.
    5. Lấy màu.
    6. `expanded` cho khối một dòng, `expandedDown` cho khối nhiều dòng.
    7. `TextFit`.
  - Lỗi và thông báo dùng đúng chữ ở spec mục 4, gom lại giống `TranslateController.report`.
- `Chup/Lens/LensWindow.swift`:
  - `NSPanel` như C1; `canBecomeKey = true` khi chưa ghim, để nhận Esc và ⌘C.
  - Chứa `LensView` và view ẩn của `TranslationHost`.
- `Chup/Lens/LensView.swift`:
  - Nền trong suốt. Mỗi khối vẽ ô nền và chữ bằng hàm vẽ của `AnnotationRenderer`, rồi vạch nhấn `NSColor.controlAccentColor` 2,5 điểm.
  - Viền khung nét đứt 1,5 điểm.
  - Giữ một `CGImage` ảnh vùng để vẽ lại chữ gốc khi cần (C5).
- `Chup/Lens/LensToolbar.swift`:
  - `NSPanel` riêng, chứa `NSHostingView` của SwiftUI, nền `NSVisualEffectView` `.popover`.
  - Đặt dưới, trên hoặc bên trong khung theo spec 2.4.
  - Nội dung:
    - Trạng thái (vòng quay + chữ).
    - Thông báo lỗi; khi thiếu gói thì kèm nút "Quản lý gói…" dùng `TranslateController.openLanguageSettings`.
    - Nút Copy, Copy gốc, Ghim (C6 mới chạy), ✕.
    - Tên cặp ngôn ngữ.
- `Chup/Lens/LensController.swift`:
  - `start()`: đóng khung cũ, chọn vùng, mở khung, chạy pipeline.
  - `close()`.
  - Đóng khung khi nhấn Esc, khi bấm ra ngoài (theo dõi chuột toàn cục, bỏ qua cú bấm trong khung và thanh công cụ) và khi `didChangeScreenParametersNotification`.
  - Copy toàn bộ bản dịch: các đoạn nối bằng dòng trống.
- Debug: `CHUP_SELFTEST=lens`.
  - Mở cửa sổ mẫu chữ tiếng Anh: tiêu đề, một đoạn ba dòng đủ dài để thử `expandedDown`, hai nút.
  - Gọi `LensController.open(target:pixelRect:image:)` trên vùng cửa sổ đó, bỏ qua bước kéo.
  - Ghi log từng pha, chụp lớp 3.

**Commit:** `feat(lens): khung dịch đè tại chỗ, thanh công cụ`

## Nhiệm vụ C5 — Xem lại chữ gốc, chọn khối, copy

- `LensView`:
  - `NSTrackingArea` (`.mouseMoved`, `.mouseEnteredAndExited`, `.activeAlways`) → khối đang trỏ.
  - Ô chữ gốc nổi:
    - `NSPanel` nhỏ dùng chung, nền `.popover`, chữ `NSColor.labelColor`.
    - Rộng bằng khối, kẹp trong khoảng 160…480 điểm; đặt dưới, hoặc trên nếu thiếu chỗ.
    - Ẩn khi khối đang được chọn hoặc đang giữ ⌥.
  - `mouseDown` / `mouseDragged` / `mouseUp` dùng `LensSelection` (theo chỉ số thứ tự đọc). Bấm chỗ trống → `clear`.
  - Khối được chọn:
    - Vẽ lại phần ảnh gốc trong `rect`.
    - Phủ màu nhấn 18 %.
    - Viền màu nhấn 1,5 điểm.
  - Giữ ⌥:
    - `flagsChanged` khi khung là cửa sổ chính.
    - Hẹn giờ 20 Hz đọc `NSEvent.modifierFlags` khi không phải (dùng lại ở C6).
    - Vẽ toàn bộ ảnh gốc, không vẽ khối.
- Thanh công cụ đổi bộ nút theo có chọn hay không (spec 2.4); "Đã copy" trong 1,5 giây.
- ⌘C khi khung là cửa sổ chính.
- Debug: `CHUP_SELFTEST_LENS=hover|select|option` đặt trạng thái tương ứng rồi chụp lớp 3.

**Commit:** `feat(lens): rê chuột xem chữ gốc, bôi đen chuyển về gốc, giữ ⌥, copy`

## Nhiệm vụ C6 — Ghim và tự dịch lại

- `Chup/Lens/LensWatcher.swift`:
  - `start(target:pixelRect:onFrame:)`: vòng lặp `Task` cứ 0,5 giây chụp `sourceRect` = vùng theo điểm, `width/height` = pixel, loại trừ cửa sổ của Chụp bằng hàm lọc của `CaptureEngine` (tách thành hàm dùng chung nếu đang `private`).
  - Lỗi 3 lần liền → gọi `onFailure`.
  - `stop()`.
- `LensController.pin()` / `unpin()`:
  - Ghim:
    - `ignoresMouseEvents = true`, `canBecomeKey = false`.
    - Viền nét liền, chấm theo dõi.
    - Gỡ theo dõi bấm ra ngoài và Esc.
    - Thanh công cụ: Bỏ ghim · Copy · ✕.
  - Mỗi khung hình đưa vào `ChangeDetector`:
    - `changed` → ẩn khối, huỷ lượt pipeline đang chạy.
    - `settled` → chạy pipeline (dùng bộ đệm).
    - `same` → không làm gì.
  - Khi ghim, rê chuột xem chữ gốc dùng hẹn giờ 20 Hz đọc `NSEvent.mouseLocation`, vì cửa sổ không nhận sự kiện chuột.
  - Bỏ ghim: dừng `LensWatcher`, trả lại hành vi C4/C5.
- `⌘⇧2` khi đang ghim: đóng khung ghim rồi chọn vùng mới.
- Debug: `CHUP_SELFTEST_LENS=pin`.
  - Ghim trên cửa sổ mẫu.
  - Sau 2 giây đổi chữ trong cửa sổ mẫu.
  - Ghi log các mốc: phát hiện đổi, đứng yên, dịch xong.
  - Đo CPU của tiến trình trong 10 giây đứng yên bằng `ps -o %cpu`, mục tiêu < 3 %.

**Commit:** `feat(lens): ghim khung, bấm xuyên qua, tự dịch lại khi chữ đổi`

## Nhiệm vụ C7 — Cài đặt, nghiệm thu

- Tab Dịch: dòng "Dịch trên màn hình: ⇧⌘2".
- `CHUP_SELFTEST_APPEARANCE=dark|light` đặt `NSApp.appearance` để chụp thanh công cụ ở hai giao diện.
- Chạy toàn bộ test lõi (131 cũ + mới).
- Chạy lại `CHUP_SELFTEST=translate` để chắc trình chỉnh sửa không đổi.
- Cập nhật spec theo những gì đã đổi khi làm (như đợt B).
- `./scripts/build-app.sh`: "verify-security: đạt", đúng 4 entitlement; chạy bản Release.
- Danh sách nghiệm thu thủ công spec 5.3 để người dùng thử.

**Commit:** `chore: nghiệm thu đợt C`
