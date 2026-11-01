# Chụp — Đợt E: Chụp trang dài (cuộn)

- Ngày: 2026-11-01
- Trạng thái: Đã làm xong (2026-11-01); spec đã cập nhật theo code
- Liên quan: [Đợt D — quay video, thanh ⌘⇧5](2026-10-30-chup-record-design.md), [Đợt A — chồng thẻ](2026-10-29-chup-overlay-stack-settings-design.md)

## 1. Mục tiêu

Chụp **một ảnh dài** của nội dung dài hơn màn hình: trang web, luồng chat Slack, file code trong Xcode, danh sách cài đặt.

- **Người dùng tự cuộn**, Chụp chỉ quan sát vùng đã chọn và **ghép** các khung thành một ảnh.
- Ảnh dài đi qua đúng đường của ảnh chụp thường: chồng thẻ, clipboard, lưu file, lịch sử, trình chỉnh sửa, dịch.

Ràng buộc giữ nguyên:
- Không thêm entitlement (vẫn đúng 4), không mã mạng, không thư viện ngoài.
- Quyền duy nhất vẫn là Ghi màn hình. **Không tự cuộn** vì phải có quyền Trợ năng.
- Chỉ dùng framework hệ thống: ScreenCaptureKit, CoreGraphics, AppKit, SwiftUI.

## 2. Trải nghiệm người dùng

### 2.1 Mở

- Thanh ⌘⇧5 có thêm nút **Cuộn** (biểu tượng `rectangle.expand.vertical`) ngay sau "Màn hình", cùng nhóm chụp:
  ```
  [ Vùng | Cửa sổ | Màn hình | Cuộn ] │ [ Quay vùng | Quay màn hình ] │ Tuỳ chọn ▾  ✕
  ```
- Menu thanh trên có thêm mục **"Chụp trang dài"**, đặt sau các mục chụp.
- Không thêm phím tắt mới.

### 2.2 Chọn vùng

- Lớp chọn vùng như ⌘⇧4, chỉ chọn vùng (không đổi sang cửa sổ), **không đóng băng màn hình** vì nội dung phải còn cuộn được.
- Vùng nhỏ hơn 64×64 điểm thì coi như huỷ.
- Mẹo cho người dùng: chọn đúng phần nội dung cuộn được, bỏ thanh bên và thanh công cụ của app.

### 2.3 Đang chụp

1. Quanh vùng hiện **viền xanh** (màu nhấn hệ thống, 2 điểm, nét đứt), nằm ngay ngoài vùng.
2. Cạnh vùng hiện một **panel điều khiển** rộng khoảng 160 điểm:
   - Dòng trạng thái:
     - "Cuộn xuống để chụp" lúc đầu.
     - "Đang ghép…" khi vừa nối thêm.
     - "Cuộn chậm lại" khi khung mới không khớp.
     - "Cuộn lên lại chỗ cũ" khi không khớp liên tục quá 1,2 giây (nội dung đã đi quá xa chỗ ghép cuối).
   - Ảnh xem trước của ảnh đang ghép, thu nhỏ theo chiều rộng panel, luôn thấy phần đáy mới nhất.
   - Kích thước hiện tại, ví dụ `1 240 × 8 420 px`.
   - Nút **Xong** (nút chính) và **Huỷ**.
3. Vị trí panel:
   - Bên phải vùng nếu đủ chỗ, không thì bên trái.
   - Vùng gần kín màn hình thì panel nằm đè vào góc dưới-phải bên trong vùng. Panel và viền đều là cửa sổ của Chụp nên **không lọt vào ảnh** (bộ lọc loại trừ app).
4. Người dùng cuộn bằng chuột hoặc trackpad, kể cả cuộn quán tính.
   - **Cuộn xuống**: phần mới được nối vào đáy ảnh.
   - **Cuộn lên**: bỏ qua. Khi cuộn xuống lại, Chụp ghép tiếp từ chỗ đã dừng.
   - **Cuộn quá nhanh** (khung mới không còn chồng lên khung đã nối): báo "Cuộn chậm lại", rồi "Cuộn lên lại chỗ cũ" nếu kéo dài. Chụp giữ nguyên chỗ ghép cuối: người dùng cuộn lên lại chỗ đó (ảnh xem trước cho biết là chỗ nào) thì ghép tiếp, không mất đoạn nào.
5. **Thanh dính** (header hoặc footer đứng yên khi nội dung cuộn) được tự nhận ra. Header chỉ có một lần ở đầu ảnh, footer một lần ở cuối.
6. Con trỏ chuột **không** có trong ảnh.
7. Ảnh đạt **30 000 px** chiều cao thì tự kết thúc như bấm Xong và báo "Đã đạt chiều dài tối đa".

### 2.4 Kết thúc

- **Xong**: nút Xong, phím Return khi panel đang nhận phím, hoặc nhấn **⌘⇧5**.
  - Ảnh dài vào chồng thẻ và đi qua đường chụp thường: tự lưu theo cài đặt, copy, lịch sử, phát âm thanh chụp.
  - Chưa cuộn lần nào thì kết quả là ảnh của vùng, như ⌘⇧4.
- **Huỷ**: nút Huỷ hoặc Esc khi panel đang nhận phím. Không tạo gì.
- Panel là cửa sổ không kích hoạt app. Khi người dùng bấm vào app khác, panel mất phím nên Esc và Return không còn tác dụng; nút bấm và ⌘⇧5 vẫn dùng được. Chụp không nghe phím toàn cục vì việc đó cần quyền Theo dõi đầu vào.
- Trong lúc đang chụp cuộn, các phím tắt chụp và quay khác bị bỏ qua.

## 3. Kiến trúc

### 3.1 Luồng

```
Nút "Cuộn" / menu "Chụp trang dài"
  └─▶ ScrollCaptureController.start()
        ├─ CaptureCoordinator.selectArea(minPoints: 64, freeze: false)
        ├─ ScrollFrameSource (SCStream, vùng, ~15 khung/giây, không con trỏ) ──▶ khung BGRA
        ├─ xử lý nền: khung ─▶ RowSignature (ChupCore) ─▶ ScrollStitcher.add (ChupCore) ─▶ StitchStep
        │      └─ appended(rows) ─▶ ScrollCanvas chép dải hàng mới (CGImage riêng)
        ├─ ScrollCaptureWindows (viền xanh + panel điều khiển, xem trước)
        └─ Xong ─▶ ScrollCanvas.compose() ─▶ CGImage ─▶ CaptureCoordinator.deliver(_:) (đường chụp thường)
```

### 3.2 Thuật toán ghép (ChupCore, không phụ thuộc AppKit)

**Dữ liệu vào:**
- Mỗi khung được rút thành `RowSignature`: với mỗi hàng điểm ảnh, lấy độ sáng xám `(77R + 150G + 29B) >> 8` tại tối đa **512 cột** chia đều. Bỏ 0,5 % mép trái (số dòng, rãnh code nằm ở đó và là thứ phân biệt các đoạn na ná nhau) và 4 % mép phải (thanh cuộn nổi hiện ra khi cuộn).
- Mảng phẳng `[UInt8]`, `rows × samples` phần tử. `RowSignature(bgra:height:bytesPerRow:columns:)` đọc thẳng từ bộ đệm BGRA, nằm trong ChupCore để luôn được tối ưu; test dùng mảng giả.

**So hai hàng:** trung bình chênh lệch tuyệt đối trên các mẫu (0–255).

**Mốc (anchor):** khung được nối gần nhất. Mỗi khung mới chỉ so với mốc, không so với khung ngay trước.

**Mỗi khung mới, theo thứ tự:**

1. **Không đổi:** mọi hàng giống mốc (chênh ≤ 2) → `unchanged`. Bỏ qua.
2. **Thanh dính:** đếm số hàng đầu giống hệt mốc ở cùng vị trí (header `H`) và số hàng cuối giống hệt (footer `F`). Mỗi phần tối đa 40 % chiều cao.
   - `H` và `F` **được khoá** ở lần khớp cuộn đầu tiên, rồi dùng cho cả phiên.
   - Ước lượng dư (ví dụ nền trắng ở đầu trang bị tính là header) không làm sai ảnh: phần đó vẫn chỉ có một lần ở đúng vị trí.
3. **Tìm độ dời `dy`** (số hàng nội dung đã cuộn lên) trong dải cuộn `[H, rows − F)`:
   - Chi phí của một ứng viên `dy` = trung bình chênh lệch giữa hàng `y + dy` của mốc và hàng `y` của khung mới, trên phần chồng nhau.
   - Phần chồng nhau phải ít nhất `max(24, 15 % dải)` hàng.
   - **Tìm thô** với mọi `dy` nguyên hợp lệ (cả âm, để nhận ra **cuộn lên**), trên tín hiệu gộp cột còn 8 mẫu, so cách 4 hàng. (Gộp hàng thì lệch pha khi `dy` không chia hết, chọn nhầm ứng viên trên trang chữ.)
   - Giữ **6 ứng viên** thô tốt nhất không sát nhau, **tinh chỉnh** mỗi cái ±2 hàng ở đủ mẫu, so cách 2 hàng.
   - Ứng viên tốt nhất có `dy = 0` → `unchanged` (nội dung đổi tại chỗ).
4. **Xác minh** (thêm sau khi thử TextEdit thật: nội dung lặp chỉ khác số dòng bị ghép nhầm): xét ứng viên theo chi phí tăng dần, chi phí ≤ 6. Trong phần chồng nhau, ít nhất **90 %** số hàng có nét (tương phản ≥ 16) phải **trùng khít**: trung bình ≤ 2 và không điểm nào lệch quá 48. Ảnh màn hình cuộn thật chép y nguyên từng điểm; nội dung chỉ "na ná" thì không qua. Cần ít nhất 4 hàng có nét.
5. **Quyết định:**
   - Không ứng viên nào qua xác minh → `noMatch`.
   - Có hai ứng viên qua xác minh cách nhau hơn 4 hàng mà ứng viên kia không tệ hơn ít nhất 1,5 lần và 2 đơn vị → mơ hồ (hoa văn lặp y hệt) → `noMatch`.
   - `dy` > 0 → `appended(dy)`. Khung mới thành mốc.
   - `dy` < 0 → `scrolledBack`. Bỏ qua, giữ mốc cũ.
   - `noMatch`: giao diện báo "Cuộn chậm lại" / "Cuộn lên lại chỗ cũ", giữ mốc cũ. `diagnostics` ghi `dy`, chi phí, số hàng trùng để chẩn đoán.
   - Cộng thêm `dy` vượt 30 000 px → `limitReached`.
   - Dải cuộn thấp hơn 48 hàng (vùng gần như toàn thanh dính) → `noMatch`.

**Dữ liệu ra:** `ScrollStitcher` không giữ pixel. Mỗi lần `appended` nó trả `StitchStep.appended(dy:rows:)` với `rows: Range<Int>`: dải hàng `[rows − F − dy, rows − F)` của khung mới cần chép vào canvas. Thêm vào đó:
- `stickyHeader` / `stickyFooter` (`H`, `F`) đã khoá.
- `totalHeight`: chiều cao ảnh nếu kết thúc lúc này (`rows + Σdy`).

**Ghép ảnh cuối** (ở app, `ScrollCanvas`):
1. Khung đầu, hàng `[0, rows − F)`: header và phần cuộn đầu tiên.
2. Lần lượt các dải `appended`.
3. Khung được nối cuối cùng, hàng `[rows − F, rows)`: footer.

Chiều cao ảnh = `rows + Σdy`.

### 3.3 Thành phần

| Thành phần | Nơi đặt | Trách nhiệm |
|---|---|---|
| `RowSignature` | ChupCore | `init(rows:samples:values:)`, `init(bgra:height:bytesPerRow:columns:)`, `sampleColumns(width:samples:leading:trailing:)`, `rowDiff`, `reduced(toSamples:)` (gộp cột). |
| `ScrollStitcher` | ChupCore | `add(_ sig: RowSignature) -> StitchStep` với `StitchStep` gồm `.first`, `.unchanged`, `.appended(dy:rows:)`, `.scrolledBack`, `.noMatch`, `.limitReached`. Đọc được `stickyHeader`, `stickyFooter`, `totalHeight`, `diagnostics`. Ngưỡng trong `ScrollTuning`; `maxHeight` mặc định 30 000. |
| `OCRTiling` | ChupCore | Bộ dịch chia ảnh cao hơn 1,25 × rộng thành các đoạn chồng mép 200 px rồi nhận dạng từng đoạn (xem 5.0). `TextRecognizer` dùng nó cho mọi ảnh. |
| `ScrollProcessor` | Chup/Scroll | Trên hàng đợi khung: tín hiệu → `ScrollStitcher` → chép dải vào `ScrollCanvas`; trả `Update` (bước, kích thước, ảnh xem trước, thời gian). |
| `ToolbarMode.scroll` | ChupCore | Thêm ca mới. `lastToolbarMode` lưu/đọc được, giá trị lạ thì về `.region` như cũ. |
| `ScrollFrameSource` | Chup/Scroll | `SCStream` của vùng, `SCStreamOutput` dạng `.screen`, BGRA, `showsCursor = false`, `minimumFrameInterval` 1/15 s, `queueDepth` 3, loại trừ app Chụp. Khung xử lý ngay trên hàng đợi nối tiếp của luồng; xử lý chậm thì ScreenCaptureKit tự bỏ khung. |
| `ScrollCanvas` | Chup/Scroll | Giữ khung đầu, các dải đã nối và khung cuối. Mỗi dải được **chép** ra bitmap riêng, không giữ tham chiếu tới bộ đệm của SCStream. `compose(footer:) -> CGImage`. `preview()` thu nhỏ rộng 280 px, chỉ phần đáy. |
| `ScrollCaptureController` | Chup/Scroll | Điều phối: chọn vùng, bật nguồn khung, chạy ghép ngoài luồng chính, cập nhật panel, xử lý Xong / Huỷ / giới hạn / lỗi, giao ảnh. Có `isActive`. |
| `ScrollCaptureWindows` | Chup/Scroll | Viền xanh nét đứt (bỏ qua chuột, ngoài vùng). `ScrollControlPanel` (panel không kích hoạt app, nhận Esc/Return) với SwiftUI `ScrollPanelView` và `ScrollPanelModel`. |
| `CaptureCoordinator` (sửa) | Chup/App | `finish(_:)` đổi thành `deliver(_ image:)` nội bộ, để ảnh dài đi chung đường lưu, lịch sử và thẻ. |
| `CaptureToolbar` (sửa) | Chup/Toolbar | Nút thứ 4 "Cuộn". |
| `MenuBarController`, `AppDelegate` (sửa) | Chup/App | Mục "Chụp trang dài". ⌘⇧5 khi đang chụp cuộn thì bằng Xong. Các phím chụp, dịch và quay bị bỏ qua khi `isActive`. Thoát app khi đang chụp cuộn thì phần đang ghép bị bỏ (không giao). |

### 3.4 Toạ độ, bộ nhớ, hiệu năng

- Vùng dùng `DisplayTarget.pointRect(ofPixels:)` như quay vùng. Kích thước khung = điểm × `scale`.
- Bộ nhớ: ảnh rộng 1 600 px, cao 30 000 px tốn khoảng 190 MB lúc ghép. Chỉ giữ dải mới, không giữ khung đầy đủ trừ khung đầu và khung cuối.
- Mục tiêu: xử lý một khung (tín hiệu + tìm `dy`) dưới 40 ms trên Apple Silicon với vùng cao 2 000 px. Đo bản tối ưu (512 mẫu, máy đang tải nặng): 13–23 ms. Trong app: trung bình 7–9 ms với vùng 1 000×840 px.
- ChupCore biên dịch `-O` cả ở cấu hình Debug (`project.yml`), để tự kiểm thử chạy đúng tốc độ thật; bản Debug không tối ưu mất 269 ms mỗi khung và bỏ sót gần hết khung.

## 4. Xử lý lỗi

| Tình huống | Xử lý |
|---|---|
| Chưa có quyền Ghi màn hình | Như ⌘⇧4 hiện tại |
| `SCStream` không bắt đầu được | Đóng viền và panel, cảnh báo "Không chụp được" |
| `SCStream` dừng giữa chừng / đổi cấu hình màn hình | Kết thúc như Xong với phần đã ghép (nếu có ít nhất khung đầu), rồi báo "Chụp cuộn bị dừng: …" |
| Đạt 30 000 px | Kết thúc như Xong, panel báo "Đã đạt chiều dài tối đa" trước khi đóng |
| Không lưu được file | Như ảnh chụp thường (thẻ báo lỗi, chọn thư mục khác) |
| Chưa có khung nào khi bấm Xong | Coi như huỷ |

## 5. Kiểm thử

### 5.0 Kiểm tra rủi ro trước (nhiệm vụ đầu tiên)

Trong bản Debug có sandbox:
- `SCStream` dạng `.screen` của một vùng nhận khung BGRA đều khoảng 15 khung/giây, không có con trỏ, không có cửa sổ của Chụp.
- Đọc pixel khung (`CVPixelBuffer`) và tạo `RowSignature` dưới 10 ms với vùng 1 600×2 000 px.
- Trình chỉnh sửa và bộ dịch mở được ảnh 1 600×30 000 px. Nếu chậm hoặc lỗi: dừng và báo người dùng để chọn giới hạn thấp hơn.

Nếu một mục không làm được: dừng và báo người dùng trước khi làm tiếp.

**Kết quả (2026-11-01):**
- Luồng khung: 43–46 khung trong 3 giây (cách nhau khoảng 70 ms), BGRA, không con trỏ, không panel của Chụp; màu khớp ảnh ⌘⇧4 (lệch ≤ 1).
- Ảnh 1 600×30 000 px: lưu lịch sử 1,4–3,8 giây, mở trình chỉnh sửa 0,17 giây, bộ nhớ khoảng 630 MB.
- **Bộ dịch hỏng với ảnh cao**: Vision đọc 0 dòng. Đo thêm: ảnh 1 600×2 400 đúng 40/40 dòng, 1 600×3 200 chỉ đúng 3/53. Đã sửa bằng `OCRTiling` (đoạn cao ≤ 1,25 × rộng, chồng 200 px): đọc đúng 500/500 dòng trong 5,5 giây. Cũng giúp ảnh chụp iPhone (cao 2,17 × rộng).

### 5.1 Test đơn vị (ChupCore, viết test trước)

Dựng một "trang" giả cao 6 000 hàng, mỗi hàng có mẫu riêng không lặp. Cắt các cửa sổ 800 hàng ở nhiều độ dời, có hoặc không kèm header/footer cố định, rồi đưa vào `ScrollStitcher`. Ghép lại theo các bước trả về và so với trang gốc từng hàng.

- Cuộn đều 100 hàng mỗi khung → ảnh khớp trang gốc.
- Độ dời thay đổi: 1, 37, 300, 640.
- Header 60 hàng và footer 40 hàng cố định → mỗi thứ chỉ một lần; phần giữa khớp trang gốc.
- Header ước lượng dư vì đầu trang trắng → ảnh vẫn khớp.
- Khung không đổi → `unchanged`.
- Cuộn lên rồi xuống lại → `scrolledBack`, sau đó ghép tiếp đúng chỗ.
- Nhảy quá phần chồng nhau → `noMatch`, mốc giữ nguyên. Khung khớp lại thì `appended`.
- Trang trắng hoàn toàn và hoa văn lặp chu kỳ 20 hàng → `noMatch`, không ghép sai.
- Nhiễu nhẹ ±1 độ sáng mỗi khung → vẫn khớp đúng `dy`.
- Trang kiểu văn bản (nền trắng, dòng chữ cách đều) và chữ sáng thưa trên nền tối: cuộn đều và nhảy quá phần chồng nhau rồi quay lại.
- Nội dung lặp chu kỳ 260 hàng chỉ khác "số dòng" ở 8/512 mẫu: không ghép nhầm, vẫn khớp đúng chỗ thật.
- `RowSignature(bgra:…)` đọc đúng độ sáng, bỏ qua đệm cuối hàng.
- Vượt `maxHeight` → `limitReached`, tổng chiều cao không quá giới hạn.
- `ToolbarMode.scroll` lưu/đọc lại được.

### 5.2 Tự kiểm thử trên app (bản Debug)

`CHUP_SELFTEST=scroll`:
1. Mở một cửa sổ mẫu ở mức `.statusBar` (để cửa sổ của người dùng không che). Cửa sổ chứa `NSScrollView` cao khoảng 5 000 điểm: các dòng đánh số, dải màu xen kẽ, header dính.
2. Bắt đầu chụp cuộn trên vùng nội dung. Cuộn bằng mã từng bước 120 điểm, chờ giữa các bước, có một lần cuộn lên. Rồi bấm Xong.
3. Ghi log: số khung, số lần `appended` / `noMatch`, chiều cao ảnh so với chiều cao mong đợi (sai lệch ≤ 2 px), header không lặp (đếm số lần màu header xuất hiện), thời gian xử lý trung bình mỗi khung.
4. Ảnh không đi vào chồng thẻ (selftest nhận ảnh thay đường giao); `CHUP_SELFTEST_KEEP=1` ghi ảnh ra tmp để xem.

Kết quả: ảnh 1 000×5 200 đúng chiều cao (lệch 0 px), header 1 lần, dải màu sai 0/4 921 hàng, 7–15 ms mỗi khung.

`CHUP_SELFTEST=scroll-text`: cửa sổ `NSTextView` thật (nền tối, 400 dòng đánh số, nội dung lặp chu kỳ 260 dòng) nằm trên cùng; công cụ dòng lệnh gửi **sự kiện cuộn chuột thật**: cuộn chậm, cuộn rất nhanh, cuộn lên lại, cuộn xuống tiếp. Hết giờ thì đọc chữ trên ảnh, kiểm số dòng tăng dần. Kết quả: ảnh liền mạch 001→112, bắt lại được chỗ cũ sau khi cuộn lên (OCR thỉnh thoảng đọc nhầm số 0/6/9, đã xem ảnh bằng mắt).

`CHUP_SELFTEST=scroll-region` (`CHUP_SELFTEST_RECT`, toạ độ toàn cục, mọi màn hình): chụp một vùng của app khác. Thử với TextEdit:
- Lần đầu cửa sổ app Claude của người dùng che TextEdit nên chụp nhầm nội dung đó; ảnh đã xoá ngay. Từ đó mỗi lần thử đều kiểm cửa sổ cần thử nằm trên cùng, không bị che, trước và sau khi chụp; bị che thì xoá ảnh không xem.
- TextEdit thật lộ lỗi ghép nhầm đoạn lặp (dòng 106 → 367) — đã sửa bằng bước xác minh (3.2 mục 4).

Không thử được trang web trong app: `WKWebView` trong sandbox cần entitlement mạng, không thêm. Thanh dính trên Safari thật nằm trong nghiệm thu thủ công.

### 5.3 Nghiệm thu thủ công

- [ ] Nút "Cuộn" trên ⌘⇧5 và mục "Chụp trang dài" trên thanh menu đều mở chụp cuộn
- [ ] Trang web dài trong Safari có thanh điều hướng dính: thanh chỉ một lần ở đầu, chữ không đứt hay lặp ở chỗ nối
- [ ] Luồng chat Slack và file code trong Xcode: ảnh đúng thứ tự, không lặp
- [ ] Cuộn trackpad nhanh có quán tính: báo "Cuộn chậm lại" khi cần; cuộn lại chậm thì ghép tiếp đúng
- [ ] Cuộn lên giữa chừng rồi xuống lại: không lặp nội dung
- [ ] Xong bằng nút, Return và ⌘⇧5; Huỷ bằng nút và Esc
- [ ] Ảnh dài mở được trình chỉnh sửa và bộ dịch; kéo ra Finder ra file PNG
- [ ] Không có viền xanh, panel hay con trỏ trong ảnh
- [ ] `./scripts/build-app.sh` in "verify-security: đạt", vẫn đúng 4 entitlement

## 6. Ngoài phạm vi

- Tự cuộn (cần quyền Trợ năng).
- Cuộn ngang; ghép hai chiều.
- Chụp theo cửa sổ (đi theo cửa sổ khi nó di chuyển hoặc đổi kích thước).
- Tự bù phần bị nhảy qua khi cuộn quá nhanh (người dùng cuộn lên lại chỗ cũ).
- Chụp trang dài thành PDF hoặc giữ chữ chọn được.
