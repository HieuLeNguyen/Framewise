# Chụp — Đợt E: Chụp trang dài (cuộn)

- Ngày: 2026-11-01
- Trạng thái: Đã duyệt thiết kế, chưa làm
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
   - Ảnh xem trước của ảnh đang ghép, thu nhỏ theo chiều rộng panel, luôn thấy phần đáy mới nhất.
   - Kích thước hiện tại, ví dụ `1 240 × 8 420 px`.
   - Nút **Xong** (nút chính) và **Huỷ**.
3. Vị trí panel:
   - Bên phải vùng nếu đủ chỗ, không thì bên trái.
   - Vùng gần kín màn hình thì panel nằm đè vào góc dưới-phải bên trong vùng. Panel và viền đều là cửa sổ của Chụp nên **không lọt vào ảnh** (bộ lọc loại trừ app).
4. Người dùng cuộn bằng chuột hoặc trackpad, kể cả cuộn quán tính.
   - **Cuộn xuống**: phần mới được nối vào đáy ảnh.
   - **Cuộn lên**: bỏ qua. Khi cuộn xuống lại, Chụp ghép tiếp từ chỗ đã dừng.
   - **Cuộn quá nhanh** (khung mới không còn chồng lên khung đã nối): báo "Cuộn chậm lại". Khung nào khớp lại thì ghép tiếp. Phần bị nhảy qua không được bù lại, nên người dùng cần cuộn lên một chút rồi xuống chậm hơn.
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
- Mỗi khung được rút thành `RowSignature`: với mỗi hàng điểm ảnh, lấy độ sáng xám (0–255) tại 64 cột chia đều, bỏ 4 % mép trái và phải để tránh thanh cuộn.
- Mảng phẳng `[UInt8]`, `rows × 64` phần tử.
- Phần đọc pixel nằm ở app; ChupCore chỉ nhận mảng này nên test được bằng dữ liệu giả.

**So hai hàng:** trung bình chênh lệch tuyệt đối trên 64 mẫu (0–255).

**Mốc (anchor):** khung được nối gần nhất. Mỗi khung mới chỉ so với mốc, không so với khung ngay trước.

**Mỗi khung mới, theo thứ tự:**

1. **Không đổi:** mọi hàng giống mốc (chênh ≤ 2) → `unchanged`. Bỏ qua.
2. **Thanh dính:** đếm số hàng đầu giống hệt mốc ở cùng vị trí (header `H`) và số hàng cuối giống hệt (footer `F`). Mỗi phần tối đa 40 % chiều cao.
   - `H` và `F` **được khoá** ở lần khớp cuộn đầu tiên, rồi dùng cho cả phiên.
   - Ước lượng dư (ví dụ nền trắng ở đầu trang bị tính là header) không làm sai ảnh: phần đó vẫn chỉ có một lần ở đúng vị trí.
3. **Tìm độ dời `dy`** (số hàng nội dung đã cuộn lên) trong dải cuộn `[H, rows − F)`:
   - Chi phí của một ứng viên `dy` = trung bình chênh lệch giữa hàng `y + dy` của mốc và hàng `y` của khung mới, trên phần chồng nhau.
   - Phần chồng nhau phải ít nhất `max(24, 15 % dải)` hàng.
   - **Tìm thô** trên tín hiệu thu nhỏ 1/4 theo chiều dọc với mọi `dy` hợp lệ. Sau đó **tinh chỉnh** ±4 hàng ở độ phân giải đầy đủ.
   - Cũng thử `dy` âm để nhận ra **cuộn lên**.
4. **Quyết định:**
   - Chi phí tốt nhất phải ≤ 6.
   - Ứng viên tốt thứ hai, cách ứng viên tốt nhất hơn 4 hàng, phải có chi phí lớn hơn ít nhất 1,5 lần. Nếu không, khung bị coi là mơ hồ (trang trắng, hoa văn lặp).
   - `dy` > 0 và đạt cả hai điều kiện → `appended(dy)`. Khung mới thành mốc.
   - `dy` < 0 → `scrolledBack`. Bỏ qua, giữ mốc cũ.
   - Không đạt → `noMatch`. Giao diện báo "Cuộn chậm lại", giữ mốc cũ.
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
| `RowSignature` | ChupCore | `init(rows:samples:)` từ mảng xám có sẵn. `rowDiff`, thu nhỏ 1/4 theo chiều dọc. |
| `ScrollStitcher` | ChupCore | `add(_ sig: RowSignature) -> StitchStep` với `StitchStep` gồm `.first`, `.unchanged`, `.appended(dy:rows:)`, `.scrolledBack`, `.noMatch`, `.limitReached`. Đọc được `stickyHeader`, `stickyFooter`, `totalHeight`. `maxHeight` mặc định 30 000. |
| `ToolbarMode.scroll` | ChupCore | Thêm ca mới. `lastToolbarMode` lưu/đọc được, giá trị lạ thì về `.region` như cũ. |
| `ScrollFrameSource` | Chup/Scroll | `SCStream` của vùng, `SCStreamOutput` dạng `.screen`, BGRA, `showsCursor = false`, `minimumFrameInterval` 1/15 s, loại trừ app Chụp. Khung đi lên hàng đợi nền nối tiếp. Đang xử lý mà có khung mới thì **chỉ giữ khung mới nhất**. |
| `ScrollCanvas` | Chup/Scroll | Giữ khung đầu, các dải đã nối và khung cuối. Mỗi dải được **chép** ra bitmap riêng, không giữ tham chiếu tới bộ đệm của SCStream. `compose() -> CGImage`. `preview(width:)` cho panel. |
| `ScrollCaptureController` | Chup/Scroll | Điều phối: chọn vùng, bật nguồn khung, chạy ghép ngoài luồng chính, cập nhật panel, xử lý Xong / Huỷ / giới hạn / lỗi, giao ảnh. Có `isActive`. |
| `ScrollCaptureWindows` | Chup/Scroll | Viền xanh nét đứt (bỏ qua chuột, ngoài vùng). Panel điều khiển SwiftUI dựng trên `KeyPanel`, có Esc/Return. |
| `CaptureCoordinator` (sửa) | Chup/App | `finish(_:)` đổi thành `deliver(_ image:)` nội bộ, để ảnh dài đi chung đường lưu, lịch sử và thẻ. |
| `CaptureToolbar` (sửa) | Chup/Toolbar | Nút thứ 4 "Cuộn". |
| `MenuBarController`, `AppDelegate` (sửa) | Chup/App | Mục "Chụp trang dài". ⌘⇧5 khi đang chụp cuộn thì bằng Xong. Các phím chụp khác bị bỏ qua khi `isActive`. Thoát app khi đang chụp cuộn thì huỷ. |

### 3.4 Toạ độ, bộ nhớ, hiệu năng

- Vùng dùng `DisplayTarget.pointRect(ofPixels:)` như quay vùng. Kích thước khung = điểm × `scale`.
- Bộ nhớ: ảnh rộng 1 600 px, cao 30 000 px tốn khoảng 190 MB lúc ghép. Chỉ giữ dải mới, không giữ khung đầy đủ trừ khung đầu và khung cuối.
- Mục tiêu: xử lý một khung (tín hiệu + tìm `dy`) dưới 40 ms trên Apple Silicon với vùng cao 2 000 px. Khung đến nhanh hơn thì bỏ, không xếp hàng.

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
- Nhiễu nhẹ ±2 độ sáng mỗi khung → vẫn khớp đúng `dy`.
- Vượt `maxHeight` → `limitReached`, tổng chiều cao không quá giới hạn.
- `ToolbarMode.scroll` lưu/đọc lại được.

### 5.2 Tự kiểm thử trên app (bản Debug)

`CHUP_SELFTEST=scroll`:
1. Mở một cửa sổ mẫu ở mức `.statusBar` (để cửa sổ của người dùng không che). Cửa sổ chứa `NSScrollView` cao khoảng 5 000 điểm: các dòng đánh số, dải màu xen kẽ, header dính.
2. Bắt đầu chụp cuộn trên vùng nội dung. Cuộn bằng mã từng bước 120 điểm, chờ giữa các bước, có một lần cuộn lên. Rồi bấm Xong.
3. Ghi log: số khung, số lần `appended` / `noMatch`, chiều cao ảnh so với chiều cao mong đợi (sai lệch ≤ 2 px), header không lặp (đếm số lần màu header xuất hiện), thời gian xử lý trung bình mỗi khung.
4. Ảnh vào chồng thẻ. Selftest dọn file nó tạo ra.

Thử trên app thật (người dùng đã đồng ý cho Claude tự cuộn khi kiểm thử): mở TextEdit với văn bản dài và một trang trong Safari. Chạy chụp cuộn, cuộn bằng sự kiện cuộn chuột gửi từ công cụ dòng lệnh, rồi xem ảnh kết quả.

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
- Bù phần bị nhảy qua khi cuộn quá nhanh.
- Chụp trang dài thành PDF hoặc giữ chữ chọn được.
