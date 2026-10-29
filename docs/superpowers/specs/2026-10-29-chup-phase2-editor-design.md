# Chụp — Giai đoạn 2: Trình chỉnh sửa ảnh

- Ngày: 2026-10-29
- Trạng thái: Đã duyệt thiết kế trong buổi trao đổi, chờ duyệt bản viết
- Tiền đề: [Giai đoạn 1 — Lõi chụp](2026-10-28-chup-phase1-capture-core-design.md). Mọi ràng buộc bảo mật ở mục 2 của spec đó áp dụng nguyên vẹn.

## 1. Mục tiêu

Chụp xong có thể mở ảnh ra để vẽ chú thích, che thông tin nhạy cảm, cắt và xoay, rồi lưu đè lên file đã chụp. Nét vẽ được giữ riêng nên mở lại vẫn sửa được từng nét. Giao diện tham khảo CleanShot X và Shottr.

### Lộ trình sau khi chốt (cập nhật so với Giai đoạn 1)

| Giai đoạn | Nội dung |
|---|---|
| 1. Lõi chụp | Như spec Giai đoạn 1 |
| **2. Trình chỉnh sửa** | Vẽ cơ bản, che thông tin, cắt và xoay (tài liệu này) |
| 3. Công cụ phụ | Chụp cuộn dọc/ngang (người dùng tự cuộn, ghép bằng Vision), OCR (Vision, offline), ghim ảnh nổi, thước đo pixel và lấy màu, chụp lại vùng trước |
| 4. Quay màn hình | MP4 / GIF, âm thanh hệ thống và micro, hiện thao tác chuột và phím |

Chụp cuộn không xin quyền Trợ năng: người dùng tự cuộn, app ghi khung hình bằng ScreenCaptureKit và tính độ dịch giữa các khung bằng `VNTranslationalImageRegistrationRequest`. App tự cuộn sẽ cần quyền Trợ năng nên không làm.

### Ngoài phạm vi Giai đoạn 2

Lớp và nhóm đối tượng, căn lề thông minh, chữ có nhiều kiểu trong một khung, emoji/sticker, tiêu điểm (spotlight), làm đẹp nền (gradient, lề, bo góc), và mọi tính năng của Giai đoạn 3–4.

## 2. Ràng buộc

- Không thêm entitlement, không thêm quyền macOS, không thư viện ngoài, không mã mạng. `scripts/verify-security.sh` phải đạt sau mỗi lần build.
- Swift 6, concurrency đầy đủ. Logic thuần đặt trong `ChupCore` và có test; mọi thứ chạm AppKit là `@MainActor`.

## 3. Trải nghiệm người dùng

### 3.1 Mở trình chỉnh sửa

- Bấm vào ảnh trên thẻ ở góc (bấm, không kéo), hoặc nút **Chỉnh sửa** hiện khi rê chuột lên thẻ. Thẻ đóng lại, cửa sổ chỉnh sửa mở ra.
- Cài đặt `openEditorAfterCapture` (mặc định **tắt**): bật thì mỗi lần chụp mở thẳng trình chỉnh sửa thay vì hiện thẻ. Công tắc nằm trong cửa sổ Cài đặt (Nhiệm vụ 16 của Giai đoạn 1).
- Khi cửa sổ Lịch sử (Nhiệm vụ 14 của Giai đoạn 1) đã có: nhấp đúp hoặc menu chuột phải **Chỉnh sửa** cũng mở trình chỉnh sửa.
- Mỗi ảnh một cửa sổ. Mở lại ảnh đang được sửa thì đưa cửa sổ đó lên trước, không mở cửa sổ thứ hai.
- Cửa sổ chỉnh sửa là cửa sổ thường; app vẫn là `LSUIElement` (không hiện ở Dock) và được kích hoạt khi mở cửa sổ để nhận phím. Kích thước ban đầu vừa ảnh, tối đa 85% màn hình đang có con trỏ.

### 3.2 Bố cục (phương án A)

```
┌─────────────────────────────────────────────────────────────┐
│ V  A  R  O  L  P  H  T  N  B  C            ↶  ↷             │  thanh công cụ
├─────────────────────────────────────────────────────────────┤
│                                                             │
│                    ảnh + nét vẽ (canvas)                    │
│                                                             │
├─────────────────────────────────────────────────────────────┤
│ ● ● ● ● ○ [+]  độ dày ───○──  (thuộc tính theo công cụ)     │
│                              Kéo ⠿   Copy   Lưu            │  thanh dưới
└─────────────────────────────────────────────────────────────┘
```

- Thanh trên: các công cụ (biểu tượng SF Symbols, tooltip ghi tên và phím tắt), hoàn tác, làm lại.
- Thanh dưới bên trái: thuộc tính của công cụ đang chọn, hoặc của nét đang được chọn. Bên phải: **Kéo** (nguồn kéo-thả ảnh đã vẽ), **Copy**, **Lưu**.
- Năm màu nhanh: đỏ, vàng, xanh lá, xanh dương, trắng, cùng một ô `NSColorWell` để chọn màu bất kỳ. App nhớ màu và độ dày cuối cùng cho từng công cụ (lưu trong `Preferences`).

### 3.3 Công cụ

| Công cụ | Phím | Cách dùng | Thuộc tính |
|---|---|---|---|
| Chọn | V | Bấm chọn nét; kéo để di chuyển; kéo tay nắm để đổi kích thước; ⌫ xoá; ⌘D nhân đôi; mũi tên bàn phím dịch 1 điểm (⇧ dịch 10 điểm) | Thuộc tính của nét đang chọn |
| Mũi tên | A | Kéo từ đuôi tới mũi; ⇧ khoá góc theo bội 45° | Màu, độ dày |
| Khung chữ nhật | R | Kéo chéo; ⇧ thành hình vuông | Màu, độ dày, viền / tô đặc, bo góc |
| Elip | O | Kéo chéo; ⇧ thành hình tròn | Màu, độ dày, viền / tô đặc |
| Đường thẳng | L | Kéo; ⇧ khoá góc 45° | Màu, độ dày |
| Bút tự do | P | Vẽ tay, làm mượt bằng Catmull-Rom, bỏ điểm cách nhau dưới 1 điểm | Màu, độ dày |
| Bút đánh dấu | H | Nét rộng, độ mờ 40%, chế độ hoà trộn multiply; ⇧ kẻ thẳng ngang | Màu |
| Chữ | T | Bấm để tạo ô chữ và gõ (dùng `NSTextView`, gõ được tiếng Việt qua bộ gõ hệ thống); nhấp đúp vào chữ có sẵn để sửa; Esc hoặc bấm ra ngoài để xong | Màu, cỡ chữ, nền (không / đặc / viền) |
| Số thứ tự | N | Mỗi cú bấm đặt một hình tròn có số tiếp theo; xoá một số thì các số lớn hơn tự giảm | Màu, cỡ |
| Che thông tin | B | Kéo chọn vùng | Pixelate (mặc định) / làm mờ / che đen |
| Cắt | C | Khung cắt có 8 tay nắm và chọn tỉ lệ: tự do, 1:1, 4:3, 16:9; Enter áp dụng, Esc huỷ | Tỉ lệ; xoay 90° trái/phải; lật ngang/dọc |

- Mũi tên, khung, elip, đường thẳng và chữ có bóng đổ nhẹ để nổi trên mọi nền. Bật/tắt bằng tuỳ chọn chung `annotationShadow` (mặc định bật).
- Che thông tin: pixelate với ô bằng `max(12 px, 1/20 cạnh ngắn của vùng)`; làm mờ Gauss bán kính 24 px; che đen là hình đặc. Mức mạnh để không khôi phục lại được nội dung. Vùng che luôn được tính từ **ảnh gốc** (không tính các nét vẽ khác), và nằm dưới mọi nét vẽ khác.

### 3.4 Thao tác chung

| Phím | Việc |
|---|---|
| ⌘Z / ⇧⌘Z | Hoàn tác / làm lại (tối đa 100 bước) |
| ⌘C | Copy ảnh đã vẽ (PNG + TIFF) |
| ⌘S | Lưu (mục 4.3) |
| ⌘+ / ⌘− / ⌘0 | Phóng to / thu nhỏ / vừa cửa sổ; chụm hai ngón trên trackpad cũng thu phóng |
| Giữ Space + kéo | Di chuyển ảnh khi đang phóng to |
| Esc | Đang vẽ dở: huỷ nét. Đang gõ chữ: kết thúc. Không có gì: đóng cửa sổ (hỏi lưu nếu có thay đổi) |

Phím một chữ chỉ có tác dụng khi không gõ chữ.

## 4. Kiến trúc

### 4.1 Thành phần

| Thành phần | Nơi đặt | Trách nhiệm |
|---|---|---|
| `Annotation` (enum có dữ liệu) | ChupCore | Một nét vẽ: `arrow`, `rect`, `ellipse`, `line`, `pen`, `highlight`, `text`, `counter`, `redact`. Mỗi nét có `id: UUID` và `style` (màu RGBA, độ dày, các tuỳ chọn riêng). Toạ độ theo **pixel của ảnh gốc**, gốc trên-trái |
| `AnnotationDocument` | ChupCore | `version`, `historyID`, `canvasSize`, `crop: CGRect?`, `rotation` (0/90/180/270), `flipH`, `flipV`, `annotations: [Annotation]`. `Codable`, `Equatable`, `Sendable` |
| `AnnotationGeometry` | ChupCore | Hit-test có dung sai, khung bao, tay nắm và đổi kích thước, khoá góc 45°, đánh lại số thứ tự, biến đổi toạ độ khi cắt/xoay/lật |
| `UndoStack` | ChupCore | Lưu ảnh chụp trạng thái `AnnotationDocument`; `push`, `undo`, `redo`, giới hạn 100 |
| `AnnotationRenderer` | ChupCore | Vẽ tài liệu lên một `CGContext` bằng Core Graphics + Core Text + Core Image (pixelate, làm mờ). Dùng chung cho màn hình và xuất file. `render(document:baseImage:) -> CGImage` |
| `EditorWindowController` | Chup/Editor | Mở/đưa lên trước cửa sổ cho một mục lịch sử; hỏi lưu khi đóng |
| `CanvasView` | Chup/Editor | `NSView` vẽ ảnh + tài liệu qua renderer (chỉ phần đang hiện), xử lý chuột/phím theo công cụ, thu phóng, ô gõ chữ |
| `EditorToolbar`, `EditorBottomBar` | Chup/Editor | SwiftUI trong `NSHostingView`, đọc/ghi một `EditorState` `@Observable` |
| `EditorState` | Chup/Editor | Công cụ hiện tại, nét đang chọn, thuộc tính, tài liệu, undo stack, cờ "có thay đổi" |
| `EditorSaver` | Chup/Editor | Xuất ảnh, ghi đè file đã xuất, cập nhật clipboard và lịch sử |

### 4.2 Luồng dữ liệu

```
Thẻ ở góc ──bấm──► EditorWindowController.open(historyID)
                       │ nạp <id>.png (ảnh gốc) + <id>.annotations.json (nếu có)
                       ▼
                  EditorState ──► CanvasView ──► AnnotationRenderer ──► màn hình
                       │ (mỗi thao tác hoàn tất → UndoStack.push)
                  ⌘S / Lưu
                       ▼
                  EditorSaver: renderer → CGImage
                       ├─► ghi đè file đã xuất (FolderAccess.withAccess, ghi nguyên tử, giữ PNG/JPG)
                       ├─► clipboard
                       └─► HistoryStore.saveEdited(id, rendered, document)
```

### 4.3 Lưu

- Ảnh gốc `<id>.png` trong lịch sử **không bao giờ** bị ghi đè.
- `HistoryStore` thêm:
  - `annotationsURL(for:) -> URL` (`<id>.annotations.json`)
  - `loadDocument(for:) throws -> AnnotationDocument?`
  - `saveEdited(id:rendered:document:) throws`: ghi JSON (nguyên tử), tạo lại `<id>-thumb.png` từ ảnh đã vẽ, cập nhật `pixelWidth/pixelHeight` của mục theo ảnh đã vẽ (thay đổi khi cắt/xoay), thêm trường `editedAt: Date?` vào `HistoryItem` (trường tuỳ chọn, chỉ mục cũ vẫn đọc được).
  - `remove` và `removeAll` xoá luôn file JSON.
- File đã xuất (`exportedPath`) bị ghi đè bằng ảnh đã vẽ, cùng định dạng với đuôi file hiện có. Nếu mục chưa từng được xuất (tắt tự lưu), **Lưu** ghi một file mới theo quy tắc đặt tên của Giai đoạn 1 và cập nhật `exportedPath`.
- Thẻ ở góc và Lịch sử dùng ảnh thu nhỏ mới sau khi lưu.

### 4.4 Định dạng JSON

```json
{
  "version": 1,
  "historyID": "…",
  "canvasSize": [2880, 1800],
  "crop": null,
  "rotation": 0, "flipH": false, "flipV": false,
  "annotations": [
    { "type": "arrow", "id": "…", "from": [120, 80], "to": [460, 300],
      "style": { "color": [1, 0.23, 0.19, 1], "width": 6, "shadow": true } }
  ]
}
```

Nét có `type` lạ (từ phiên bản sau) được bỏ qua khi đọc và **giữ nguyên dạng thô** khi ghi lại, để không làm mất dữ liệu. `version` lớn hơn bản app hiểu được thì mở ở chế độ chỉ xem kèm thông báo.

## 5. Xử lý lỗi

| Tình huống | Xử lý |
|---|---|
| Không ghi được file đã xuất (mất quyền, thư mục bị xoá) | Cửa sổ giữ nguyên; dải đỏ "Không lưu được file" + nút "Chọn thư mục khác". Clipboard và lịch sử vẫn được cập nhật |
| JSON hỏng | Đổi tên thành `<id>.annotations.corrupt-<thời điểm>.json`, mở ảnh gốc với tài liệu trống, báo "Không đọc được nét vẽ cũ" |
| Ảnh gốc của mục lịch sử không còn | Không mở trình chỉnh sửa, báo "Ảnh gốc không còn" |
| Đóng cửa sổ khi có thay đổi chưa lưu | Hộp thoại Lưu / Không lưu / Huỷ |
| Thoát app khi còn cửa sổ chưa lưu | Hỏi từng cửa sổ như trên |
| Ảnh rất lớn | Canvas chỉ vẽ vùng đang hiện; kết quả pixelate/làm mờ của mỗi vùng che được lưu đệm theo (khung vùng, chế độ) |

## 6. Kiểm thử

### 6.1 Test đơn vị (ChupCore, viết test trước)

- Mã hoá/giải mã JSON từng loại nét; nét lạ được giữ nguyên khi ghi lại; `version` cao hơn bị nhận ra.
- Hit-test: trúng mũi tên/đường thẳng trong dung sai `max(6, độ dày)`; trúng viền khung rỗng nhưng không trúng phần ruột; trúng khung tô đặc ở ruột.
- Tay nắm: kéo từng tay nắm cho ra khung đúng, kéo qua cạnh đối diện thì khung được chuẩn hoá.
- Khoá góc 45° với ⇧.
- Đánh lại số thứ tự khi xoá.
- `UndoStack`: undo/redo, đẩy trạng thái mới xoá nhánh redo, giới hạn 100.
- Biến đổi toạ độ: xoay 90° bốn lần trở về như cũ; cắt rồi bỏ cắt giữ nguyên toạ độ nét.
- `HistoryStore.saveEdited`: ảnh gốc không đổi, JSON và ảnh thu nhỏ được ghi, kích thước mục cập nhật theo cắt.

### 6.2 Test bộ vẽ

Dựng tài liệu mẫu trên ảnh nền xám, xuất ra `CGImage` và kiểm tra pixel: viền khung đỏ là đỏ, ruột khung rỗng giữ màu nền, vùng che đen là đen, vùng pixelate khác ảnh gốc và đồng màu trong mỗi ô.

### 6.3 Tự kiểm thử trên app

Cờ chỉ có ở bản Debug: `CHUP_SELFTEST=editor` mở trình chỉnh sửa với một tài liệu mẫu đủ 11 công cụ, rồi chụp màn hình để so bằng mắt.

### 6.4 Nghiệm thu thủ công

- [ ] Vẽ đủ 11 công cụ; ⇧ khoá góc/tỉ lệ đúng
- [ ] Gõ chữ tiếng Việt có dấu bằng Telex/VNI, sửa lại chữ đã gõ
- [ ] Lưu, đóng, mở lại từ thẻ: từng nét vẫn chọn và sửa được
- [ ] ⌘S ghi đè đúng file trong thư mục lưu; clipboard có ảnh đã vẽ
- [ ] Che thông tin: phóng to file xuất ở 400% không đọc được chữ bị che
- [ ] Cắt 16:9 rồi xoay 90°: nét vẽ đi theo ảnh; ảnh thu nhỏ và kích thước lịch sử đúng
- [ ] Kéo nút Kéo vào Finder, Zalo, Xcode
- [ ] Đóng khi chưa lưu thì được hỏi
- [ ] `./scripts/build-app.sh` in "verify-security: đạt"
