# Kế hoạch triển khai — Đợt B: Nhận chữ và dịch ảnh

- Spec: [`../specs/2026-10-29-chup-translate-design.md`](../specs/2026-10-29-chup-translate-design.md)
- Ngày: 2026-10-29
- Quy ước như các kế hoạch trước:
  - Mỗi nhiệm vụ một commit.
  - Logic thuần trong `ChupCore` làm TDD: viết test đỏ → code xanh → commit.
  - Mỗi nhiệm vụ có giao diện thì tự kiểm thử bằng bản Debug (`scripts/build-debug-test.sh`) và chụp cửa sổ để xem.

## Ghi chú kỹ thuật chung

- **Deployment target là macOS 15.0.** `TranslationSession(installedSource:target:)` chỉ có từ macOS 26, nên **mọi lần dịch đều đi qua `.translationTask(configuration)`** (có từ macOS 15). API này lo luôn hộp thoại tải gói ngôn ngữ. Spec mục 3.2 cập nhật theo.
- **Vision:** dùng API Swift `RecognizeTextRequest` (macOS 15) với `recognitionLevel = .accurate`, `usesLanguageCorrection = true`, `automaticallyDetectsLanguage = true`.
  - Khung trả về là toạ độ chuẩn hoá, gốc dưới-trái. Đổi sang pixel ảnh gốc, gốc trên-trái, như mọi chú thích.
- **Màu chữ tương phản:** dùng lại `AnnotationRenderer.contrastingText(on:)` có sẵn, không viết `ContrastColor` mới. Chỉ thêm test cho các trường hợp spec nêu.
- **Thứ tự vẽ:** khối dịch được chèn ở **đầu** `annotations`, để mũi tên, khung… người dùng vẽ luôn nằm trên bản dịch.
- **Bảo mật:** không thêm entitlement. `verify-security` đã chặn `URLSession`/`NWConnection`; Translation và Vision là framework hệ thống trong `/System/Library/`, nên vẫn đạt.

## Nhiệm vụ B1 — Kiểm tra rủi ro: dịch trong sandbox thật (chặn các nhiệm vụ sau)

- `Chup/Translate/TranslationHost.swift`, bản tối thiểu:
  - Một `NSHostingView` 1×1 trong một cửa sổ, chứa view SwiftUI với `.translationTask(config) { session in … }`.
  - Gán `config = .init(source: src, target: tgt)` để kích hoạt.
  - Gọi `session.translations(from:)` theo lô.
- `Chup/Translate/TextRecognizer.swift`: `func recognize(_ image: CGImage) async throws -> [RecognizedLine]` (tạm khai báo `RecognizedLine` ở đây, B3 chuyển vào ChupCore).
- Debug: `CHUP_SELFTEST=translate-probe`.
  - Dựng ảnh mẫu có chữ tiếng Anh, nhận chữ.
  - Đoán ngôn ngữ bằng `NLLanguageRecognizer`, in `LanguageAvailability().status(from:to: vi)`.
  - Dịch sang `vi`, ghi kết quả vào `~/Library/Containers/com.nguyenvanhieu.Chup/Data/tmp/translate-probe.txt` và `NSLog`.
- **Chạy trong bản Debug có sandbox, ký như thường.** Kỳ vọng:
  - Vision ra đúng các dòng chữ.
  - Gói `vi` chưa có thì hộp thoại tải của macOS hiện ra. Người dùng tải xong thì dịch được.
- **Cổng quyết định:** nếu sandbox chặn hộp thoại tải hoặc chặn dịch, **dừng lại và báo người dùng**, kèm lỗi cụ thể và các phương án.
  - Lưu ý cần người dùng: lần đầu phải bấm "Tải" trong hộp thoại của macOS. Mình không tự bấm thay.

**Commit:** `spike(translate): nhận chữ và dịch trong sandbox`

## Nhiệm vụ B2 — Lõi: chú thích `translation`, nút gạt, cài đặt (TDD)

`ChupCore/Annotation.swift`:

```swift
case translation(rect: CGRect, original: String, translated: String, background: RGBA, foreground: RGBA)
```

- Mã hoá JSON:
  - Các khoá: `"type": "translation"`, `rect`, `original`, `translated`, `background`, `foreground`.
  - Thiếu `foreground` thì tự tính bằng `contrastingText(on: background)`.
- Mọi `switch` trên `Kind` phải xử lý trường hợp mới:
  - `AnnotationGeometry.bounds/hits`: bấm trong khung là trúng.
  - `AnnotationHandles`: 8 tay nắm như `rect`, gồm cả `resizing` và di chuyển.
  - `EditorTool.tool(for:)` trả `.select`.
- `AnnotationDocument.showTranslation: Bool = true`:
  - Giải mã bằng `decodeIfPresent`, thiếu khoá thì `true`.
  - Không tăng `currentVersion`, vì bản cũ vẫn đọc được: khoá lạ bị bỏ qua, loại lạ thành `unknown`.
- `Preferences`:
  - `translateTarget: String`. Mặc định: ngôn ngữ đầu tiên trong `Locale.preferredLanguages` nếu có trong danh sách truyền vào, không thì `"vi"`.
  - `autoTranslate: Bool = false`.

**Test** (`AnnotationCodingTests`, `DocumentTests`, `HandleTests`, `AnnotationGeometryTests`, `PreferencesTests`):
- Mã hoá rồi giải mã giữ nguyên dữ liệu.
- Thiếu `foreground` vẫn đọc được.
- Tài liệu cũ không có `showTranslation` đọc ra `true`.
- Bấm trong khung là trúng.
- Kéo tay nắm `bottomRight` đổi đúng khung.
- Mặc định và lưu/đọc lại của hai khoá `Preferences` mới.

**Commit:** `feat(core): chú thích bản dịch và nút gạt Gốc/Bản dịch`

## Nhiệm vụ B3 — Lõi: gộp đoạn, co chữ, lấy màu nền (TDD)

- `ChupCore/TextBlocks.swift`:
  - `public struct RecognizedLine: Sendable, Equatable { text, rect, confidence }`.
  - `public struct TextBlock: Sendable, Equatable { rect, lines, text, lineHeight }`.
  - `public enum TextBlockGrouper { static func group(_ lines: [RecognizedLine]) -> [TextBlock] }`, theo đúng ngưỡng ở spec mục 3.2:
    - khoảng cách dọc ≤ 0,8 × chiều cao dòng;
    - chiều cao chênh ≤ 35 %;
    - phần chồng ngang ≥ 30 % dòng hẹp hơn.
  - Sắp thứ tự đọc. Nối chữ bằng dấu cách, riêng dòng trước kết thúc bằng `. : ! ?` thì xuống dòng.
- `ChupCore/TextFit.swift`: `static func fontSize(for text: String, in size: CGSize, lineHeight: CGFloat) -> CGFloat`.
  - Tìm nhị phân trong khoảng 8…min(72, 1,2 × lineHeight).
  - Đo bằng `TextLayout` có sẵn (CoreText), cùng hàm mà renderer dùng để xuống dòng.
- `ChupCore/BackgroundSampler.swift`: `static func color(around rect: CGRect, in image: CGImage) -> RGBA`.
  - Lấy trung vị từng kênh của các pixel trên viền dày 2 px, cách khung 3 px ra ngoài, kẹp trong biên ảnh.
  - Ảnh được vẽ vào bitmap sRGB 8-bit một lần cho mỗi lần dịch. Hàm nhận thêm `BitmapSnapshot` để không vẽ lại.

**Test** (`TextBlockTests`, `TextFitTests`, `BackgroundSamplerTests`, dữ liệu dựng tay):
- Hai cột chữ tách thành 2 đoạn.
- 3 dòng thân gộp thành 1 đoạn.
- Tiêu đề cao gấp 2 lần tách khỏi thân.
- Thứ tự đọc đúng.
- Có dấu chấm thì xuống dòng.
- Chữ ngắn có cỡ ≤ 1,2 × lineHeight.
- Chữ dài co lại nhưng không dưới 8, và vừa ô khi đo lại.
- Nền trắng có chữ đen ra màu trắng.
- Khung chạm mép ảnh không bị crash.
- `contrastingText`: nền trắng ra đen, nền xanh đậm ra trắng.

**Commit:** `feat(core): gộp đoạn chữ, co cỡ chữ, lấy màu nền`

## Nhiệm vụ B4 — Lõi: vẽ khối dịch (TDD)

- `AnnotationRenderer`:
  - Vẽ `.translation`: ô nền bo 2 px, chữ `translated` theo `TextFit`, lề trong 0,15 × cỡ chữ, căn trái, xuống dòng theo bề rộng ô.
  - Bỏ qua mọi khối dịch khi `document.showTranslation == false`. Áp dụng cho cả canvas, nhờ ảnh nền đệm sẵn, lẫn khi xuất ảnh.
- Canvas (`CanvasView`) dựng lại ảnh nền đệm sẵn khi `showTranslation` đổi.

**Test** (`AnnotationRendererTests`):
- Khối dịch che chữ gốc: pixel giữa khối bằng màu nền.
- `showTranslation = false` cho ảnh giống hệt khi không có khối.
- Chú thích `rect` đặt sau khối dịch vẫn nằm trên.

**Commit:** `feat(core): vẽ khối dịch`

## Nhiệm vụ B5 — Dịch trong trình chỉnh sửa: `TranslateController`

- `Chup/Translate/TextRecognizer.swift`: hoàn thiện, trả `[RecognizedLine]` của ChupCore.
- `Chup/Translate/Translator.swift`:
  - `detectLanguage(_ text: String) -> (Locale.Language, Double)?` bằng `NLLanguageRecognizer`.
  - `availability(from:to:)`.
  - `translate(_ texts: [String], from:to:, host:) async throws -> [String?]`: `nil` là đoạn dịch lỗi. Dùng `translations(from:)` theo lô; lô lỗi thì thử lại từng đoạn.
- `TranslationHost` gắn vào cửa sổ trình chỉnh sửa, dưới thanh dưới, kích thước 0.
  - Dùng `CheckedContinuation` để biến `.translationTask` thành hàm `async`.
  - Huỷ thì `config.invalidate()`.
- `Chup/Editor/TranslateController.swift` (`@MainActor @Observable`):
  - `phase: idle | recognizing | translating | failed(String)`, `cachedLines: [RecognizedLine]?`.
  - `start()`, `cancel()`, `toggleOriginal()`, `copyText()`.
  - `start()` làm như sau:
    1. Nhận chữ, hoặc dùng `cachedLines`.
    2. Gộp thành đoạn.
    3. Đoán ngôn ngữ. Nếu trùng ngôn ngữ đích thì hiện `notice` và dừng.
    4. Kiểm tra cặp ngôn ngữ có được hỗ trợ không.
    5. Dịch.
    6. Lấy màu nền cho từng đoạn.
    7. Dựng các khối dịch, xoá khối cũ, chèn khối mới vào đầu danh sách, đặt `showTranslation = true`.
    8. `state.commit(doc)`, gói tất cả thành một bước hoàn tác.
  - Thông báo lỗi đúng chữ trong bảng ở spec mục 4.
  - Đóng cửa sổ hoặc nhấn Esc khi đang chạy thì `cancel()`.
- `CHUP_SELFTEST=translate` (thay `translate-probe`):
  - Mở ảnh mẫu, gồm một tiêu đề, một đoạn 2 dòng và 2 nút.
  - Dịch, chụp cửa sổ.
  - `CHUP_SELFTEST_TRANSLATE=original` thì chuyển sang "Gốc".

**Commit:** `feat(translate): nhận chữ và dịch trong trình chỉnh sửa`

## Nhiệm vụ B6 — Giao diện trình chỉnh sửa

- `EditorBars`:
  - Thanh công cụ có nút **Dịch** (biểu tượng `translate`). Khi tài liệu có khối dịch, nút đổi thành `Picker` phân đoạn **Gốc | Bản dịch**.
  - Thanh dưới có dòng trạng thái (vòng quay + "Đang nhận chữ…" / "Đang dịch…" + nút Huỷ) và nút **Copy chữ**, hiện khi đã có `cachedLines` hoặc khối dịch.
- Phím tắt, qua `EditorWindowController` (cùng chỗ xử lý ⌘Z):
  - **⌘T**: chưa có bản dịch thì dịch, có rồi thì chuyển Gốc/Bản dịch.
  - **⌘⇧C**: copy chữ.
  - **Esc** khi đang dịch: huỷ.
- Dịch lại khi đã có khối dịch: `NSAlert` "Thay bản dịch hiện có?". Nút Dịch lại nằm trong menu ⋯ cạnh nút gạt.
- Sửa chữ dịch:
  - `CanvasInteraction`: nhấp đúp vào khối dịch, ở mọi công cụ, thì `beginTextEditing(existing:)`.
  - `TextEditing`: hỗ trợ `.translation`. Ô gõ cố định đúng bề rộng khối, nền bằng `background`, chữ bằng `foreground`, cỡ chữ theo `TextFit`. Kết thúc thì cập nhật `translated`, khung giữ nguyên.
- Chọn, di chuyển, đổi kích thước và Delete đã chạy nhờ B2. Kiểm tra tay nắm hiện đúng.

**Commit:** `feat(editor): nút Dịch, Gốc/Bản dịch, Copy chữ, sửa bản dịch`

## Nhiệm vụ B7 — Thẻ, tự dịch, Cài đặt

- `ThumbnailCardView`: nút **Dịch** (biểu tượng `translate`) ngay bên trái bút chì, chỉ hiện khi `item != nil`. Thêm `CardActions.translate`.
- `EditorCoordinator.open(_ itemID:, translate: Bool = false, lines: [RecognizedLine]? = nil)`:
  - Mở xong thì `translateController.cachedLines = lines` và `start()`.
  - Nếu cửa sổ đã mở thì đưa lên trước rồi `start()`. Có bản dịch rồi thì hỏi thay hay không, như B6.
- `AppDelegate`, sau khi chụp:
  - `autoTranslate` bật thì chạy `Task(priority: .utility)`: nhận chữ → đếm chữ cái ≥ 3 → đoán ngôn ngữ (độ tin ≥ 0,5) và khác ngôn ngữ đích → `open(item, translate: true, lines:)`.
  - `afterCapture == .editor` thì chỉ mở một lần, có dịch.
  - Lỗi thì im lặng.
- `SettingsView` thêm tab **Dịch**:
  - Bộ chọn ngôn ngữ đích lấy từ `LanguageAvailability().supportedLanguages`.
    - Tên hiển thị dùng `Locale(identifier: "vi").localizedString(forIdentifier:)`.
    - Sắp theo tên, gộp các biến thể vùng trùng tên (giữ mã ngắn nhất).
  - Công tắc "Tự dịch sau khi chụp".
  - Nút "Quản lý gói ngôn ngữ…" mở `x-apple.systempreferences:com.apple.Localization-Settings.extension`.
  - Ghi chú về việc dịch chạy trên máy.
- `SettingsModel`: hai thuộc tính mới.

**Commit:** `feat(app): nút Dịch trên thẻ, tự dịch sau khi chụp, tab Cài đặt Dịch`

## Nhiệm vụ B8 — Tự kiểm thử, nghiệm thu

- Chạy `CHUP_SELFTEST=translate` (cả `original`), `stack` (thẻ có nút Dịch), `settings` (tab Dịch). Chụp lại để kiểm tra.
- Chạy toàn bộ test lõi.
- `./scripts/build-app.sh` phải in "verify-security: đạt".
- Cập nhật spec theo những thay đổi khi làm.
- Những mục ở spec mục 5.3 mà tự kiểm thử không làm được (tải gói, tắt Wi-Fi, chụp trang web thật, tự dịch tiếng Nhật) thì ghi rõ để người dùng thử tay.

**Commit:** `chore: nghiệm thu đợt B`
