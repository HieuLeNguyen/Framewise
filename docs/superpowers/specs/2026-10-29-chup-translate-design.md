# Chụp — Đợt B: Nhận chữ và dịch ảnh

- Ngày: 2026-10-29
- Trạng thái: Đã duyệt thiết kế trong buổi trao đổi
- Liên quan: [Giai đoạn 2 — trình chỉnh sửa](2026-10-29-chup-phase2-editor-design.md), [Đợt A — chồng thẻ, Cài đặt](2026-10-29-chup-overlay-stack-settings-design.md)

## 1. Mục tiêu

- Chụp xong có thể **dịch chữ trong ảnh** sang ngôn ngữ mong muốn (mặc định tiếng Việt), bản dịch **đè lên đúng chỗ chữ gốc** như Live Text / Google Lens.
- Bản dịch là **một lớp trong trình chỉnh sửa**: bật/tắt để so với bản gốc, sửa được từng đoạn, lưu ra ảnh đã dịch, mở lại vẫn sửa được.
- Bắt đầu dịch bằng **nút Dịch** (thẻ, trình chỉnh sửa) hoặc **tự dịch sau khi chụp** (tuỳ chọn, mặc định tắt).
- **Copy chữ** trong ảnh (gốc hoặc đã dịch).

Ràng buộc bảo mật giữ nguyên:
- Không thêm entitlement, không thêm quyền, không mã mạng.
- Nhận chữ (Vision) và dịch (Translation) đều chạy trên máy. Gói ngôn ngữ do macOS tải và quản lý, không phải app.
- Không dùng chiến lược `highFidelity` của `TranslationSession`; để mặc định.

## 2. Trải nghiệm người dùng

### 2.1 Bắt đầu dịch

| Nơi | Cách |
|---|---|
| Thẻ trong chồng | Nút **Dịch** (biểu tượng `translate`) cạnh bút chì ở góc trên, khi rê chuột. Bấm thì mở trình chỉnh sửa và dịch ngay. Chỉ hiện khi mục có trong lịch sử. |
| Trình chỉnh sửa | Nút **Dịch** trên thanh công cụ, phím **⌘T**. |
| Tự động | Cài đặt → Dịch → "Tự dịch sau khi chụp" bật: chụp xong app nhận chữ ngầm. Có chữ và ngôn ngữ khác ngôn ngữ đích thì tự mở trình chỉnh sửa và dịch; không có chữ hoặc đã đúng ngôn ngữ thì không làm gì. Thẻ vẫn hiện như thường. |

Trong lúc xử lý, thanh dưới của trình chỉnh sửa hiện "Đang nhận chữ…" rồi "Đang dịch…" kèm vòng quay. Bấm Dịch lần nữa hoặc Esc thì huỷ.

### 2.2 Bản dịch trên ảnh

- Mỗi **đoạn chữ** (các dòng gần nhau gộp lại) thành một **khối dịch**:
  - Phủ một ô màu nền lấy từ viền quanh chữ gốc, che chữ gốc.
  - Chữ dịch vẽ trong ô, màu tương phản với nền (đen hoặc trắng), cỡ chữ tự co cho vừa ô, căn trái, xuống dòng theo bề rộng ô.
- Có bản dịch rồi thì nút Dịch đổi thành nút gạt **Gốc | Bản dịch** (⌘T để chuyển). "Gốc" ẩn toàn bộ khối dịch.
- Công cụ Chọn (V):
  - Bấm vào khối dịch để chọn, kéo để di chuyển, kéo tay nắm để đổi kích thước (chữ co lại theo).
  - Bấm đúp để **sửa chữ dịch** (như sửa chữ thường, gõ tiếng Việt được).
  - Delete xoá khối, chỗ đó hiện lại chữ gốc.
- Dịch lại khi đã có bản dịch: hỏi "Thay bản dịch hiện có?" rồi xoá các khối cũ (một bước hoàn tác) và dịch lại.
- Hoàn tác/làm lại áp dụng cho cả việc thêm bản dịch, sửa, xoá khối.

### 2.3 Copy chữ

- Nút **Copy chữ** trên thanh dưới khi đã có kết quả nhận chữ, phím **⌘⇧C**.
- Đang ở "Bản dịch": copy chữ dịch; đang ở "Gốc": copy chữ gốc. Các đoạn nối bằng dòng trống, theo thứ tự đọc (trên xuống, trái sang).
- Chưa dịch thì ⌘⇧C nhận chữ rồi copy chữ gốc, không dịch.

### 2.4 Lưu

- Lưu và xuất ảnh vẽ đúng như đang thấy: ở "Bản dịch" thì ảnh có bản dịch; ở "Gốc" thì không.
- Khối dịch lưu trong `<id>.annotations.json` nên mở lại vẫn sửa được.

### 2.5 Cài đặt — tab mới "Dịch"

| Mục | Khoá `Preferences` | Mặc định |
|---|---|---|
| Ngôn ngữ đích (danh sách ngôn ngữ `LanguageAvailability().supportedLanguages`, tên hiển thị tiếng Việt) | `translateTarget` (mã BCP-47) | Ngôn ngữ đầu tiên của hệ thống nếu được hỗ trợ, không thì `vi` |
| Tự dịch sau khi chụp | `autoTranslate` | Tắt |
| Nút "Quản lý gói ngôn ngữ…" | — | Mở Cài đặt hệ thống → Chung → Ngôn ngữ & Vùng |

Ghi chú dưới mục: "Dịch chạy trên máy. Lần đầu dịch một cặp ngôn ngữ, macOS sẽ hỏi tải gói ngôn ngữ."

## 3. Kiến trúc

### 3.1 Luồng

```
ảnh nguồn ─▶ TextRecognizer (Vision) ─▶ [dòng + khung]
           ─▶ TextBlockGrouper ─▶ [đoạn]
           ─▶ NLLanguageRecognizer ─▶ ngôn ngữ nguồn
           ─▶ Translator (TranslationSession, theo lô) ─▶ [chữ dịch]
           ─▶ BackgroundSampler + ContrastColor ─▶ màu nền, màu chữ
           ─▶ [Annotation.translation] ─▶ EditorState.commit (một bước hoàn tác)
```

Mọi toạ độ là **toạ độ pixel ảnh gốc** như các chú thích khác, nên cắt/xoay/lật không làm lệch bản dịch.

### 3.2 Thành phần

| Thành phần | Nơi đặt | Trách nhiệm |
|---|---|---|
| `Annotation.Kind.translation(TranslationBlock)` | ChupCore | Loại chú thích mới. `TranslationBlock`: `rect`, `original`, `translated`, `background`, `foreground`, `lineHeight` (chiều cao dòng gốc, giới hạn cỡ chữ dịch). JSON `"type": "translation"`; bản cũ đọc thành `unknown` và giữ nguyên. |
| `AnnotationDocument.showTranslation: Bool` | ChupCore | Nút gạt Gốc/Bản dịch, mặc định `true`, lưu cùng tài liệu. Thiếu khoá khi giải mã thì `true`. |
| `RecognizedLine` | ChupCore | `text`, `rect` (pixel ảnh gốc, gốc trên-trái), `confidence`. |
| `TextBlockGrouper` | ChupCore | Gộp dòng thành đoạn: hai dòng liền nhau thuộc cùng đoạn khi khoảng cách dọc ≤ 0,8 × chiều cao dòng, chiều cao chênh ≤ 35 %, và phần chồng ngang ≥ 30 % dòng hẹp hơn. Sắp đoạn theo thứ tự đọc. Chữ trong đoạn nối bằng dấu cách (giữ xuống dòng nếu dòng trước kết thúc bằng `.`, `:`, `!`, `?`). |
| `TextFit` | ChupCore | Cỡ chữ lớn nhất (đơn vị pixel ảnh gốc, giới hạn 8…72, không lớn hơn 1,2 × chiều cao dòng gốc) để chữ vừa ô, dùng `TextLayout` (CoreText) có sẵn. |
| `BackgroundSampler` | ChupCore | Màu nền = trung vị các pixel trên viền ngoài khung (dày 2 px, ra ngoài 3 px). |
| Màu chữ | ChupCore | Dùng lại `AnnotationRenderer.contrastingText(on:)`: đen hoặc trắng theo độ sáng của nền. |
| `TranslationLayout` | ChupCore | Khối một dòng mà chữ dịch không vừa ở 0,85 × chiều cao dòng gốc thì giãn sang phải, tới mép ảnh (chừa 4 px) hoặc trước khối bên cạnh (chừa 8 px). |
| `AnnotationRenderer` (mở rộng) | ChupCore | Vẽ khối dịch: ô nền (bo góc 2 px) + chữ theo `TextFit`. Bỏ qua khi `showTranslation == false`. |
| `TextRecognizer` | Chup/Translate | Bọc Vision `RecognizeTextRequest` (`.accurate`, tự đoán ngôn ngữ, sửa lỗi chính tả). Trả `[RecognizedLine]`. |
| `Translator` | Chup/Translate | Đoán ngôn ngữ nguồn bằng `NLLanguageRecognizer`; kiểm tra `LanguageAvailability`; dịch theo lô qua `TranslationHost` (app hỗ trợ macOS 15, còn `TranslationSession(installedSource:)` chỉ có từ macOS 26). |
| `TranslationHost` | Chup/Translate | View SwiftUI ẩn gắn trong cửa sổ trình chỉnh sửa. Mọi lần dịch đi qua `.translationTask(configuration)`; thiếu gói thì macOS tự hiện hộp thoại tải. |
| `TranslateController` | Chup/Editor | Điều phối trong một trình chỉnh sửa: trạng thái (`idle`, `recognizing`, `translating`, `failed(message)`), huỷ, dựng khối dịch, commit. |
| `EditorBars` (sửa) | Chup/Editor | Nút Dịch / nút gạt Gốc|Bản dịch; Copy chữ; dòng trạng thái. |
| `CanvasInteraction`, `TextEditing` (sửa) | Chup/Editor | Chọn, di chuyển, đổi kích thước, sửa chữ dịch. |
| `ThumbnailCardView` (sửa) | Chup/QuickOverlay | Nút Dịch. |
| `EditorCoordinator` (sửa) | Chup/Editor | `open(item:, translate: Bool)`. |
| `AppDelegate` (sửa) | Chup/App | Tự dịch sau khi chụp. |
| `SettingsView` (sửa) | Chup/Settings | Tab "Dịch". |

### 3.3 Tự dịch sau khi chụp

1. Chụp xong, sau khi lưu lịch sử: nếu `autoTranslate` bật thì chạy `TextRecognizer` ở nền (ưu tiên `utility`).
2. Có ít nhất 3 ký tự chữ cái và ngôn ngữ đoán được khác `translateTarget` (độ tin ≥ 0,5) thì `EditorCoordinator.open(item:, translate: true)`.
3. Kết quả nhận chữ được chuyển sang trình chỉnh sửa để khỏi nhận lại.
4. Nếu `afterCapture == .editor` thì chỉ mở một trình chỉnh sửa (có dịch).

## 4. Xử lý lỗi

| Tình huống | Xử lý |
|---|---|
| Không thấy chữ | Thanh dưới: "Không tìm thấy chữ trong ảnh" (tự ẩn sau 4 giây) |
| Ảnh đã ở ngôn ngữ đích | "Ảnh đã là tiếng Việt" (tên ngôn ngữ đích); không tạo khối |
| Không đoán được ngôn ngữ | Thử dịch với nguồn `nil` để hệ thống tự đoán; vẫn lỗi thì báo "Không nhận ra ngôn ngữ" |
| Cặp ngôn ngữ không hỗ trợ | "Chưa hỗ trợ dịch từ Tiếng Nhật sang …" |
| Thiếu gói ngôn ngữ | Hộp thoại tải của macOS. Bấm Huỷ thì báo "Cần tải gói ngôn ngữ để dịch" + nút "Quản lý gói ngôn ngữ…" |
| Một đoạn dịch lỗi | Bỏ qua đoạn đó (giữ chữ gốc), các đoạn khác vẫn dịch; báo "Không dịch được N đoạn" |
| Đóng trình chỉnh sửa khi đang dịch | Huỷ tác vụ, không commit |
| Tự dịch: lỗi bất kỳ | Im lặng, không mở trình chỉnh sửa |

## 5. Kiểm thử

### 5.0 Kiểm tra rủi ro trước (Nhiệm vụ đầu tiên)

Trong bản Debug có sandbox thật, không có `network.client`:
- `LanguageAvailability().status` trả đúng.
- `.translationTask` hiện được hộp thoại tải gói; tải xong thì `.translationTask` dịch được.
- Vision `RecognizeTextRequest` nhận được chữ tiếng Anh, Nhật, Việt.

Nếu sandbox chặn dịch: dừng lại và báo người dùng trước khi làm tiếp.

### 5.1 Test đơn vị (ChupCore, viết test trước)

- `Annotation.translation`: mã hoá → giải mã giữ nguyên; JSON thiếu `foreground` vẫn đọc được (tự tính); bản không biết loại này đọc thành `unknown`.
- `AnnotationDocument.showTranslation`: mặc định `true`; JSON cũ không có khoá thì `true`.
- `TextBlockGrouper`: hai cột chữ tách thành hai đoạn; đoạn 3 dòng gộp thành một; dòng tiêu đề cỡ lớn tách khỏi đoạn thân; thứ tự đọc đúng; nối chữ giữ xuống dòng sau dấu chấm.
- `TextFit`: chữ ngắn không vượt 1,2 × chiều cao dòng; chữ dài co lại vừa ô; không nhỏ hơn 8.
- `BackgroundSampler`: nền trắng có chữ đen → trắng; khung chạm mép ảnh không lỗi.
- Màu chữ tương phản: nền trắng → đen; nền xanh đậm → trắng.
- `TranslationLayout`: khối một dòng giãn sang phải khi chữ dịch dài; dừng trước khối bên cạnh; khối nhiều dòng giữ nguyên.
- `AnnotationRenderer`: `showTranslation = false` thì ảnh giống hệt khi không có khối dịch.
- `Preferences`: `translateTarget`, `autoTranslate` mặc định và lưu/đọc lại.

### 5.2 Tự kiểm thử trên app (bản Debug)

`CHUP_SELFTEST=translate`: tạo ảnh mẫu có chữ tiếng Anh (một tiêu đề, một đoạn hai dòng, hai nút), mở trình chỉnh sửa và dịch sang tiếng Việt; chụp cửa sổ để so. `CHUP_SELFTEST_TRANSLATE=original` chuyển sang "Gốc"; `=edit` nhấp đúp sửa chữ dịch của một nút. `CHUP_SELFTEST=settings CHUP_SELFTEST_TAB=translate` mở tab Dịch.

### 5.3 Nghiệm thu thủ công

- [ ] Chụp một trang web tiếng Anh, bấm Dịch trên thẻ: trình chỉnh sửa mở, bản dịch tiếng Việt đè đúng chỗ, đọc được
- [ ] Gốc | Bản dịch chuyển qua lại; ⌘T cũng chuyển
- [ ] Sửa chữ một khối, xoá một khối, hoàn tác được
- [ ] Lưu ở "Bản dịch": file có bản dịch; mở lại từ lịch sử vẫn sửa được
- [ ] Copy chữ ở hai chế độ ra đúng chữ
- [ ] Bật "Tự dịch sau khi chụp", chụp chữ tiếng Nhật: tự mở và dịch; chụp chữ tiếng Việt: không mở
- [ ] Lần đầu dịch cặp mới: macOS hỏi tải gói; Huỷ thì báo lỗi có nút mở Cài đặt
- [ ] Rút mạng (tắt Wi-Fi) sau khi đã tải gói: vẫn dịch được
- [ ] `./scripts/build-app.sh` in "verify-security: đạt"

## 6. Ngoài phạm vi

- Dịch chữ viết tay, chữ dọc (tiếng Nhật dọc) — Vision có thể nhận được nhưng không tối ưu bố cục.
- Giữ kiểu chữ/màu chữ gốc trong bản dịch.
- Dịch một vùng chọn riêng trong ảnh (sau này có thể thêm).
- Phím tắt toàn cục "chụp và dịch".
