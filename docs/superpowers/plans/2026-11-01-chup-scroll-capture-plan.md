# Kế hoạch triển khai — Đợt E: Chụp trang dài (cuộn)

- Spec: [`../specs/2026-11-01-chup-scroll-capture-design.md`](../specs/2026-11-01-chup-scroll-capture-design.md)
- Ngày: 2026-11-01
- Quy ước như các kế hoạch trước:
  - Mỗi nhiệm vụ một commit.
  - Logic thuần trong `ChupCore` làm TDD.
  - Nhiệm vụ có giao diện thì tự kiểm thử bằng bản Debug và chụp riêng cửa sổ của app. Chụp ngay sau khi hiện, vì người dùng có thể đang bấm chuột trên máy.
  - Trước khi chạy bản Debug: tắt bản Release đang chạy (theo pid), vì app chỉ cho một phiên.

## Ghi chú kỹ thuật chung

- **Thư mục mới:** `Chup/Scroll/`. Chạy `xcodegen generate` sau khi thêm tệp (`build-debug-test.sh` đã làm).
- **Nguồn khung:**
  - `SCStream` + `addStreamOutput(_, type: .screen, sampleHandlerQueue:)` trên một hàng đợi nối tiếp riêng.
  - Bộ lọc: `CaptureEngine.regionFilter(display:)`, loại trừ cả app Chụp.
  - `SCStreamConfiguration`:
    - `sourceRect` = vùng (điểm, gốc trên-trái);
    - `width/height` = điểm × `scale`;
    - `pixelFormat = kCVPixelFormatType_32BGRA`, `colorSpaceName = CGColorSpace.sRGB`;
    - `showsCursor = false`;
    - `minimumFrameInterval = 1/15 s`, `queueDepth = 3`.
  - Bỏ các khung có `SCFrameStatus` khác `.complete`.
- **Xử lý khung** chạy ngay trong hàng đợi của luồng khung, theo thứ tự:
  1. Khoá `CVPixelBuffer`.
  2. Tạo `RowSignature`.
  3. Gọi `ScrollStitcher.add`.
  4. Chép dải hàng mới (nếu có).
  5. Gửi trạng thái về `MainActor`.

  Xử lý chậm thì SCStream tự bỏ khung (hàng đợi sâu 3). Không tự xếp hàng.
- **Chép pixel:** chép byte ra `Data` riêng rồi tạo `CGImage` bằng `CGDataProvider`. Không dùng `CGContext.makeImage` trên bộ nhớ của `CVPixelBuffer`, vì SCStream dùng lại bộ đệm.
- **Độ sáng xám:** `(77·R + 150·G + 29·B) >> 8`.
- **Không quyền mới:** chỉ Ghi màn hình. ⌘⇧5 là phím Carbon đã đăng ký sẵn. Không nghe phím toàn cục.
- **Bảo mật:** không thêm entitlement, không mã mạng; `verify-security` phải đạt.

## Nhiệm vụ E1 — Kiểm tra rủi ro (chặn các nhiệm vụ sau)

Bản Debug có sandbox, `CHUP_SELFTEST=scroll-probe`:

1. Mở cửa sổ mẫu ở mức `.statusBar`, có hoạt ảnh (ô màu chạy dọc).
   - Bật `SCStream` dạng `.screen` cho đúng vùng đó trong 3 giây.
   - Ghi log:
     - số khung nhận được và khoảng cách trung bình giữa hai khung (mong đợi khoảng 66 ms);
     - kích thước khung, định dạng pixel;
     - thời gian tạo tín hiệu hàng (64 mẫu mỗi hàng, đo trên khung thật).
2. Đặt con trỏ (bằng `CGWarpMouseCursorPosition` từ công cụ ngoài) vào giữa vùng: khung không có con trỏ. Một panel Chụp đè lên vùng: khung không có panel.
3. So một điểm ảnh của khung (sRGB) với ảnh ⌘⇧4 cùng vùng: màu chênh ≤ 2 mỗi kênh.
4. Tạo ảnh giả 1 600×30 000 px:
   - Mở bằng trình chỉnh sửa: ghi log thời gian mở và bộ nhớ (`task_info`).
   - Chạy nhận dạng chữ của bộ dịch trên ảnh đó: ghi log thời gian và số dòng.

**Cổng quyết định:** mục nào hỏng hoặc quá chậm thì dừng. Ví dụ: trình chỉnh sửa mở hơn 3 giây, hoặc dùng hơn 1,5 GB bộ nhớ. Báo người dùng kèm số đo và phương án (hạ giới hạn chiều cao, hoặc mở trình chỉnh sửa ở tỉ lệ thu nhỏ).

**Commit:** `spike(scroll): luồng khung vùng và ảnh rất cao trong sandbox`

## Nhiệm vụ E2 — Lõi ghép ảnh (TDD)

| Tệp | Nội dung |
|---|---|
| `ChupCore/RowSignature.swift` | `public struct RowSignature: Sendable { rows: Int; samples: Int; values: [UInt8] }`. Thêm `init(rows:samples:values:)` và `static func sampleColumns(width:samples:margin:) -> [Int]` (bỏ 4 % mỗi mép). Thêm `func rowDiff(_ a: Int, _ other: RowSignature, _ b: Int) -> Double` (trung bình chênh lệch tuyệt đối) và `func downsampled(by: Int) -> RowSignature` (trung bình mỗi nhóm hàng). Vòng lặp nóng dùng `withUnsafeBufferPointer`. |
| `ChupCore/ScrollStitcher.swift` | Xem dưới. |
| `ChupCore/Preferences.swift` | `ToolbarMode` thêm `.scroll`, đặt sau `.screen` để ←/→ trên thanh đi đúng thứ tự. |

**`ScrollStitcher`:**

```swift
public struct ScrollTuning: Sendable {
    var sameRow = 2.0        // hai hàng coi như giống nhau
    var maxCost = 6.0        // chi phí tối đa để chấp nhận dy
    var ambiguity = 1.5      // ứng viên thứ hai phải tệ hơn ít nhất ngần này lần
    var separation = 4       // ứng viên thứ hai phải cách xa hơn ngần này hàng
    var minOverlapRows = 24, minOverlapFraction = 0.15
    var maxStickyFraction = 0.4, minBandRows = 48
    var coarse = 4, refine = 4
    var maxHeight = 30_000
}
public enum StitchStep: Equatable, Sendable {
    case first                                // khung đầu, thành mốc
    case unchanged, scrolledBack, noMatch, limitReached
    case appended(dy: Int, rows: Range<Int>)  // hàng của khung mới cần chép
}
public final class ScrollStitcher {
    public init(tuning: ScrollTuning = .init())
    public func add(_ sig: RowSignature) -> StitchStep
    public private(set) var stickyHeader: Int, stickyFooter: Int  // khoá sau lần appended đầu
    public private(set) var totalHeight: Int                       // rows + Σdy
}
```

Mỗi khung, theo thứ tự:
1. Khung đầu → `.first`.
2. Chưa khoá thanh dính thì đếm `H`/`F` (hàng đầu/cuối giống mốc ở cùng vị trí, tối đa 40 %).
3. Dải cuộn `[H, rows − F)` thấp hơn `minBandRows` → `.noMatch`.
4. Tìm thô trên tín hiệu thu nhỏ `coarse` với mọi `dy` trong `[−maxDy, maxDy]`, rồi tinh chỉnh ±`refine` ở độ phân giải đầy đủ. `maxDy` = dải − phần chồng tối thiểu.
5. `dy` tốt nhất bằng 0, hoặc chi phí tại `dy = 0` ≤ `sameRow` → `.unchanged`.
6. Chi phí tốt nhất > `maxCost`, hoặc không đạt điều kiện mơ hồ → `.noMatch`.
7. `dy < 0` → `.scrolledBack`.
8. `totalHeight + dy > maxHeight` → `.limitReached`.
9. Còn lại: `.appended(dy, rows: (rows − F − dy)..<(rows − F))`. Khoá `H`/`F`, khung mới thành mốc.

**Test** (`ChupCoreTests/ScrollStitcherTests.swift`):
- Hàm trợ giúp:
  - `page(rows:seed:)`: mỗi hàng 64 mẫu giả ngẫu nhiên có hạt giống, không lặp.
  - `window(page, at:, height:, header:, footer:, noise:)`.
  - `rebuild(steps, frames)`: ghép lại theo đúng quy tắc của spec mục 3.2, so với trang gốc từng hàng.
- Các ca theo spec 5.1:
  - cuộn đều;
  - `dy` gồm 1, 37, 300, 640;
  - header 60 / footer 40;
  - header dư vì đầu trang trắng;
  - khung không đổi;
  - cuộn lên rồi xuống lại;
  - nhảy quá phần chồng nhau rồi khớp lại;
  - trang trắng;
  - hoa văn chu kỳ 20 hàng;
  - nhiễu ±1;
  - `limitReached`.
- `RowSignature`:
  - `sampleColumns` bỏ đúng mép;
  - `rowDiff` bằng 0 với hàng giống nhau;
  - `downsampled` đúng số hàng.
- `Preferences`: `lastToolbarMode = .scroll` lưu và đọc lại được.

**Commit:** `feat(core): ghép khung cuộn thành ảnh dài, nhận thanh dính`

## Nhiệm vụ E3 — Nguồn khung và canvas

- `Chup/Scroll/ScrollFrameSource.swift`:
  - `final class ScrollFrameSource: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable`.
  - Gồm `start(display:rect:engine:) async throws`, `stop() async`, `onFrame: (CVPixelBuffer) -> Void` (gọi trên hàng đợi khung) và `onFailure`.
- `Chup/Scroll/ScrollProcessor.swift`, chỉ chạy trên hàng đợi khung:
  - Giữ `ScrollStitcher` và `ScrollCanvas`.
  - `process(_ buffer:) -> Update`, với `Update { step, totalSize, preview: CGImage?, millis }`.
  - Tính `RowSignature` từ BGRA tại các cột mẫu.
- `Chup/Scroll/ScrollCanvas.swift`:
  - Gồm `setFirst(_ buffer:)`, `append(_ buffer:, rows:)`, `setLast(_ buffer:)` (giữ bản chép của cả khung được nối gần nhất, vì `F` chỉ biết sau khi khoá; khung đầu cũng giữ nguyên rồi cắt lúc ghép) và `compose(header:footer:) -> CGImage?`. Ghép theo spec 3.2: khung đầu `[0, rows − F)`, các dải, rồi chân `[rows − F, rows)`.
  - `preview`: bitmap thu nhỏ theo chiều rộng 280 px, mỗi lần nối thì vẽ thêm dải thu nhỏ.
  - Bảng màu sRGB, 8 bit, `premultipliedFirst | byteOrder32Little`.
- Test thuần trên app chưa có. Kiểm bằng bước E4 (selftest) và log `millis`.

**Commit:** `feat(scroll): luồng khung vùng, tín hiệu hàng, canvas ghép`

## Nhiệm vụ E4 — Điều phối, viền, panel, gắn vào app

- `Chup/Scroll/ScrollCaptureWindows.swift`:
  - `ScrollBorderWindow`: như `RecordingFrameWindow` nhưng màu nhấn, nét đứt (`CAShapeLayer` với `lineDashPattern`).
  - `ScrollControlPanel`:
    - Dựng trên `KeyPanel`, thêm Return.
    - SwiftUI: dòng trạng thái, ảnh xem trước (căn đáy, cắt phần trên, cao tối đa bằng vùng), kích thước `1 240 × 8 420 px`, hai nút Xong (`.borderedProminent`) và Huỷ.
    - Vị trí theo spec 2.3: phải → trái → trong góc dưới-phải.
- `Chup/Scroll/ScrollCaptureController.swift`:
  - Trạng thái: `idle`, `selecting`, `capturing`, `finishing`. Thuộc tính `isActive`.
  - `start()`: kiểm quyền, rồi `coordinator.selectArea(minPoints: 64, freeze: false)`, rồi `begin(area)`.
  - `begin(_ area:)` (selftest gọi thẳng): hiện viền và panel, bật `ScrollFrameSource`.
  - Cập nhật panel từ mỗi `Update`:
    - `.noMatch` → "Cuộn chậm lại", tự về "Cuộn xuống để chụp" sau 1,5 giây không có `noMatch` mới;
    - `.appended` → "Đang ghép…";
    - `.limitReached` → `finish(reason:)`.
  - `finish()`: dừng luồng, `compose` trên hàng đợi khung, đóng cửa sổ, rồi `coordinator.deliver(image)`. Có lý do thì báo sau.
  - `cancel()`: dừng, đóng, không giao gì.
  - Đổi cấu hình màn hình hoặc luồng lỗi → `finish(reason:)` với phần đã ghép.
- `CaptureCoordinator`:
  - `finish(_:)` đổi thành `deliver(_ image:)` (bỏ `private`).
- `CaptureToolbar`:
  - Thêm `item(.scroll, "rectangle.expand.vertical", "Cuộn")` sau "Màn hình".
- `MenuBarController`:
  - Thêm mục "Chụp trang dài" sau "Chụp toàn màn hình", gọi `onScroll`.
- `AppDelegate`:
  - `toolbarPicked(.scroll)` và `onScroll` → `scroll.start()`.
  - `toolbarKey()`: chụp cuộn đang chạy thì `finish()`; đang quay thì dừng quay (như cũ); còn lại mở/đóng thanh.
  - `capture(_:)`, ⌘⇧2 và lệnh quay bỏ qua khi `scroll.isActive`; `scroll.start()` bỏ qua khi `record.isActive`.
  - `applicationShouldTerminate`: đang chụp cuộn thì `cancel()`.
- Debug `CHUP_SELFTEST=scroll` (`Chup/Scroll/ScrollSelftest.swift`), theo spec 5.2:
  1. Dựng cửa sổ mẫu 500×600 điểm ở mức `.statusBar`:
     - `NSScrollView` có tài liệu lật (`isFlipped`), cao 5 000 điểm;
     - mỗi dòng 40 điểm, có nhãn "Dòng N" và một dải 8 điểm ở mép trái tô màu riêng theo N;
     - header dính 44 điểm màu hồng nằm ngoài vùng cuộn, trong vùng chụp.
  2. `begin` trên vùng nội dung. Cuộn bằng mã:
     - từng bước 120 điểm, mỗi 250 ms;
     - một lần lên 240 điểm rồi xuống tiếp;
     - tổng cuộn xuống ròng 2 000 điểm.
     Rồi `finish()`.
  3. Kiểm và ghi log:
     - Chiều cao ảnh = (600 + 2 000) × `scale`, sai lệch ≤ 2 px.
     - Số dải hồng cao ≥ 10 px trong cột x = 4 bằng đúng 1.
     - Màu của dải mép trái từng hàng ảnh khớp màu dòng mong đợi (vẽ lại tài liệu bằng `bitmapImageRepForCachingDisplay`). Hàng sai ≤ 1 %.
     - Số `appended`, `noMatch`, `scrolledBack`, `millis` trung bình.
  4. Chụp riêng panel lúc đang ghép để xem giao diện. Dọn file selftest tạo ra.
- Debug `CHUP_SELFTEST=scroll-region` với `CHUP_SELFTEST_RECT=x,y,w,h` (điểm, gốc trên-trái toàn cục) và `CHUP_SELFTEST_SECONDS=n`:
  - `begin` trên vùng đó, chờ `n` giây (lúc đó mình cuộn từ ngoài), rồi `finish()`.
  - Ghi ảnh ra `tmp/scroll-result.png` trong container để xem. Dùng cho E5.
- Chạy lại `toolbar` selftest, chụp thanh có 6 nút.

**Commit:** `feat(scroll): chụp trang dài — chọn vùng, ghép trực tiếp, panel Xong/Huỷ`

## Nhiệm vụ E5 — Thử app thật, nghiệm thu

- Công cụ ngoài trong `/private/tmp/claude-501/sck`:
  - `scroll <x> <y> <dy> <count> <ms>`: đưa con trỏ tới (x, y) bằng `CGWarpMouseCursorPosition`, rồi gửi `count` sự kiện `CGEvent(scrollWheelEvent2Source:units: .pixel …)`, mỗi `ms` mili giây.
  - `winrect <owner>`: in khung cửa sổ trên cùng của một app (đọc `kCGWindowOwnerName`, không cần AppleScript).
- Thử, mỗi lần mở đúng cửa sổ cần thử lên trước, chỉ chụp vùng của nó:
  1. TextEdit với văn bản dài mình tạo trong scratchpad.
  2. Safari mở một file HTML cục bộ trong scratchpad, có thanh điều hướng `position: sticky` và footer cố định. Không mở trang trên mạng.
  3. Cuộn nhanh (bước 600 px, 20 ms) để thấy "Cuộn chậm lại", rồi cuộn chậm lại.
  4. Xem `scroll-result.png`: thanh dính một lần, chữ không đứt ở chỗ nối. Xoá ảnh sau khi xem.
- Mở ảnh dài trong trình chỉnh sửa và chạy dịch một lần.
- Chạy toàn bộ test lõi; chạy lại selftest `record`, `stack`, `lens-select` để chắc không hỏng.
- Cập nhật spec theo những gì đã đổi khi làm, ghi kết quả 5.0.
- `./scripts/build-app.sh`: "verify-security: đạt", đúng 4 entitlement; chạy lại bản Release.
- Gửi người dùng danh sách nghiệm thu thủ công trong spec 5.3.

**Commit:** `chore: nghiệm thu đợt E`
