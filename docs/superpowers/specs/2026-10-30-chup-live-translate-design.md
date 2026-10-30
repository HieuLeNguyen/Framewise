# Chụp — Đợt C: Dịch trực tiếp trên màn hình

- Ngày: 2026-10-30
- Trạng thái: Đã duyệt thiết kế trong buổi trao đổi
- Liên quan: [Đợt B — nhận chữ và dịch ảnh](2026-10-29-chup-translate-design.md)
- Các đợt sau (không thuộc spec này): D — quay video toàn màn hình/vùng và thanh công cụ ⌘⇧5; E — chụp trang dài.

## 1. Mục tiêu

- Nhấn **⌘⇧2**, kéo qua vùng có chữ: bản dịch **hiện đè ngay tại chỗ** trên màn hình. Không mở trình chỉnh sửa, không lưu ảnh, không vào lịch sử.
- Xem lại chữ gốc **từng phần**: rê chuột lên một khối, bôi đen nhiều khối, hoặc giữ ⌥ để xem toàn bộ.
- **Ghim** khung để dùng khi chơi game hoặc xem phần mềm: khung đứng yên, chữ trong khung đổi thì tự dịch lại; chuột bấm xuyên qua khung xuống app bên dưới.
- Phần điều khiển theo giao diện Sáng/Tối của máy; khối dịch theo màu nền nội dung; đủ nổi bật nhưng không chói.

Ràng buộc bảo mật giữ nguyên:
- Không thêm entitlement, không thêm quyền (chỉ Ghi màn hình như cũ), không mã mạng.
- Không dùng quyền Trợ năng: không theo dõi phím toàn cục; trạng thái phím ⌥ đọc bằng `NSEvent.modifierFlags`.
- Ảnh chụp vùng dịch chỉ nằm trong bộ nhớ, không ghi ra đĩa.

## 2. Trải nghiệm người dùng

### 2.1 Bắt đầu

| Cách | Hành vi |
|---|---|
| Phím **⌘⇧2** | Hiện lớp chọn vùng như ⌘⇧4 (cùng kính lúp, nhãn kích thước). Kéo xong là dịch. Esc huỷ. |
| Menu thanh trên | Mục "Dịch trên màn hình" (nhãn ⇧⌘2), đặt ngay dưới "Chụp toàn màn hình". |

Chỉ chọn vùng, không có chế độ chọn cửa sổ (phím Space không đổi chế độ).

Vùng nhỏ hơn 8×8 điểm thì coi như huỷ.

### 2.2 Khung dịch (một lần)

1. Kéo xong, **khung** hiện ngay ở đúng vùng đó: viền nét đứt 1,5 điểm màu nhấn của hệ thống (`controlAccentColor`), bên dưới là **thanh công cụ** nhỏ.
2. Thanh công cụ hiện vòng quay + "Đang nhận chữ…" rồi "Đang dịch…". Khối nào dịch xong thì **hiện ngay**, không đợi cả vùng.
3. Xong thì các **khối dịch** hiện trong khung, đè đúng chỗ chữ gốc:
   - Mỗi đoạn văn là một khối; tiêu đề và dòng lẻ là khối riêng (dùng `TextBlockGrouper` của đợt B).
   - Nền khối lấy từ màu quanh chữ gốc; chữ đen hoặc trắng cho đủ tương phản; cỡ chữ tự co cho vừa (như đợt B).
   - Mỗi khối có **vạch màu nhấn** dày 2,5 điểm ở mép trái (bo tròn, cách trên dưới 3 điểm) để nhận ra là chữ dịch.
   - Đoạn văn mà chữ dịch phải co dưới 0,75 × chiều cao dòng gốc thì **giãn khối xuống** phần nền đồng màu ngay bên dưới (không quá khối kế tiếp, chừa 4 px); vẫn không đủ thì giữ cỡ chữ đã co.
   - Khối một dòng giãn sang phải như đợt B.
4. Phần khung không có chữ trong suốt: vẫn thấy nội dung gốc.

Tắt khung: **Esc** (khi khung đang được chọn; bấm vào khung để chọn lại), nút ✕, hoặc nhấn ⌘⇧2 lần nữa (bắt đầu chọn vùng mới, khung cũ đóng). **Bấm ra ngoài không đóng khung**, để lỡ chạm sang màn hình khác không làm mất bản dịch.

### 2.3 Xem lại chữ gốc

| Thao tác | Kết quả |
|---|---|
| Rê chuột lên một khối | Một ô nổi hiện chữ gốc của khối đó, ngay **dưới** khối (không đủ chỗ thì phía trên), rộng bằng khối, tối thiểu 160 điểm, tối đa 480 điểm, xuống dòng đủ cả đoạn. Rời chuột thì ẩn. |
| Kéo chuột qua nhiều khối (bôi đen) | Các khối từ khối bắt đầu tới khối đang trỏ (theo thứ tự đọc) **chuyển về chữ gốc**: khung bỏ vẽ khối đó nên thấy thẳng chữ thật bên dưới, kèm viền màu nhấn + nền nhấn nhạt. Bấm một khối: chọn riêng khối đó. Bấm ra chỗ trống trong khung: bỏ chọn. |
| Giữ **⌥ Option** | Toàn bộ khung hiện chữ gốc (khung bỏ vẽ mọi khối); thả ra là về bản dịch. |
| ⌘C | Có chọn: copy bản dịch của các khối chọn. Không chọn: copy toàn bộ bản dịch. |

### 2.4 Thanh công cụ

- Nằm dưới khung, căn trái theo khung; không đủ chỗ dưới thì đặt trên; khung chạm cả hai mép thì đặt bên trong, góc dưới-trái.
- Nền vật liệu hệ thống (SwiftUI `.regularMaterial`), tự theo giao diện Sáng/Tối của máy.
- Nút:
  - Không chọn khối: **Copy** (bản dịch toàn bộ) · **Copy gốc** · **Ghim**
  - Có chọn: **Copy bản dịch** · **Copy gốc** (của các khối chọn) · **Ghim**
- **Nút đóng ✕** là nút tròn 22 điểm nằm đè lên **góc trên-phải của khung** (panel riêng, bấm được cả khi khung ghim), không nằm trên thanh công cụ.
- Bên phải là tên cặp ngôn ngữ, ví dụ "Anh → Việt".
- Copy xong, nút đổi thành "Đã copy" trong 1,5 giây.
- Thông báo lỗi (mục 4) hiện ngay trên thanh này thay cho các nút Copy.

### 2.5 Ghim (cho game)

Bấm **Ghim** thì khung chuyển sang chế độ ghim:

- Khung **cho chuột bấm xuyên qua** xuống app bên dưới (game vẫn chơi được).
- Viền khung đổi thành nét liền; góc trên-trái có chấm nhỏ màu nhấn khi đang theo dõi.
- Thanh công cụ thu thành: **Bỏ ghim** · **Copy**; nút ✕ ở góc khung vẫn bấm được. Thanh này vẫn bấm được; "Bỏ ghim" luôn hiện, kể cả lúc chữ đang đổi hoặc đang dịch.
- Khung **luôn nằm trên** các cửa sổ khác, ở mọi Space, kể cả trên app toàn màn hình.
- Esc **không** đóng khung (khung ghim không nhận phím, để không vướng khi chơi). Đóng bằng ✕ hoặc ⌘⇧2 (chọn vùng mới thay thế).
- Rê chuột lên khối vẫn hiện chữ gốc (theo dõi vị trí chuột, không chặn chuột). Giữ ⌥ vẫn xem toàn bộ chữ gốc. Không bôi đen được khi đang ghim.
- **Tự dịch lại:**
  - Cứ 0,5 giây chụp lại vùng ở cỡ nhỏ (rộng tối đa 320 px), loại trừ cả app Chụp nên không chụp phải khung dịch hay ô chữ gốc. Bộ lọc chụp dùng lại, làm mới mỗi 5 giây.
  - Thu ảnh về lưới 64×64 thang xám; có **ít nhất 2 ô chênh hơn 6 mức xám** so với lần trước là **đã đổi** (một chữ ngắn đổi trong vùng lớn vẫn nhận ra, nhiễu nhẹ thì không).
  - Khi đổi: ẩn ngay các khối cũ (thấy chữ gốc), chờ tới khi **hai lần chụp liền nhau giống nhau** (nội dung đứng yên), chụp lại một ảnh nét ở độ phân giải thật rồi mới nhận chữ và dịch.
  - Đoạn chữ đã dịch trước đó thì lấy lại từ bộ nhớ đệm (tối đa 200 đoạn), không dịch lại.
  - Đang nhận chữ hoặc dịch mà nội dung đổi tiếp: huỷ lượt đó, đợi đứng yên lại.
- Bỏ ghim: dừng theo dõi, khung trở lại như 2.2 với kết quả hiện tại.

### 2.6 Màu sắc

| Phần | Theo |
|---|---|
| Viền khung, vạch khối, viền chọn | Màu nhấn của hệ thống |
| Thanh công cụ, ô chữ gốc khi rê chuột | Giao diện Sáng/Tối của máy (vật liệu và màu chữ hệ thống); đổi giao diện thì đổi ngay |
| Nền và chữ của khối dịch | Màu nền nội dung bên dưới (lấy mẫu như đợt B) |
| Nền khối đang chọn | Màu nhấn 18 % đè lên ảnh gốc |

### 2.7 Cài đặt

Tab **Dịch** thêm một dòng chỉ đọc: "Dịch trên màn hình: ⇧⌘2". Ngôn ngữ đích dùng chung `translateTarget`. Không thêm khoá `Preferences`.

## 3. Kiến trúc

### 3.1 Luồng

```
⌘⇧2 ─▶ SelectionController (chỉ vùng) ─▶ DisplayTarget + pixelRect
     ─▶ LensController.open
          ├─ ảnh vùng (cắt từ ảnh màn hình đã đóng băng lúc chọn)
          ├─ LensPipeline: TextRecognizer ─▶ TextBlockGrouper ─▶ ngôn ngữ ─▶ TranslationHost (dùng bộ đệm)
          │               ─▶ BackgroundSampler ─▶ TranslationLayout (phải, xuống) ─▶ [LensBlock]
          └─ LensWindow (khung) + LensToolbar
Ghim ─▶ LensWatcher: SCScreenshotManager mỗi 0,5 s ─▶ ChangeDetector ─▶ (đứng yên) ─▶ LensPipeline
```

Toạ độ khối là pixel của ảnh vùng (gốc trên-trái); khung hiển thị chia cho `scale` của màn hình.

### 3.2 Thành phần

| Thành phần | Nơi đặt | Trách nhiệm |
|---|---|---|
| `KeyCombo.lens` | ChupCore | ⌘⇧2 (`kVK_ANSI_2` = 0x13). |
| `ChangeDetector` | ChupCore | `feed(BitmapSnapshot) -> .same/.changed/.settled`: thu về 64×64 thang xám, đếm ô chênh > 6 mức; ≥ 2 ô là đổi; `settled` là lần đầu giống lần trước sau một chuỗi đổi. |
| `TranslationLayout.expandedDown` | ChupCore | Giãn khối nhiều dòng xuống nền đồng màu theo mục 2.2; dừng trước khối kế tiếp (chừa 4 px) và mép ảnh. |
| `BackgroundSampler.isUniform(_:in:tolerance:)`, `uniformColor` | ChupCore | Vùng có đồng màu không (mọi pixel lấy mẫu cách trung vị ≤ `tolerance`, mặc định 12/255 mỗi kênh); `uniformColor` trả màu trung vị. |
| `TextBlockGrouper` (sửa) | ChupCore | Không gộp dòng kế khi nó là mục riêng của danh sách: mở đầu bằng chữ hoa/số/gạch đầu dòng, dòng trước không kết thúc bằng dấu câu và có dấu hai chấm hoặc ≤ 4 từ (hàng cài đặt, nút xếp dọc). Dùng chung với trình chỉnh sửa. |
| `LensSelection` | ChupCore | Khoảng chọn theo thứ tự đọc: `begin(i)`, `extend(to:)`, `select(i)`, `clear()`, `indices`. |
| `TranslationCache` | ChupCore | Từ điển LRU `(nguồn, đích, chữ) → bản dịch`, tối đa 200. |
| Khối dịch | ChupCore | Dùng lại `TranslationBlock` của đợt B (không thêm kiểu mới). |
| `LensModel` | Chup/Lens | Trạng thái khung: pha, khối, thông báo, cặp ngôn ngữ, chọn, ghim, ⌥, khối đang trỏ, nút vừa copy. |
| `LensPipeline` | Chup/Lens | Từ `CGImage` ra `[TranslationBlock]`, dùng lại `TextRecognizer`, `Translator`, `TranslationHost`, `TranslationCache`; báo lỗi theo mục 4. |
| `LensController` | Chup/Lens | Một khung tại một thời điểm; trạng thái `recognizing`, `translating`, `shown`, `pinned`, `message`; mở, đóng, ghim, copy. |
| `LensWindow` | Chup/Lens | `NSPanel` không kích hoạt, trong suốt, mức `.statusBar`, `canJoinAllSpaces` + `fullScreenAuxiliary`. Ghim: `ignoresMouseEvents = true`. Chứa view ẩn của `TranslationHost`. |
| `LensView` | Chup/Lens | Vẽ khối, vạch nhấn (sát bên trái khối, không đè chữ), viền chọn; theo dõi rê chuột và kéo. |
| `LensTipPanel` | Chup/Lens | Ô nổi chữ gốc (`NSVisualEffectView` `.popover`). |
| `LensController` | Chup/Lens | Hẹn giờ 20 lần/giây đọc `NSEvent.modifierFlags` (⌥) và, khi ghim, `NSEvent.mouseLocation` (khối đang trỏ). |
| `LensToolbar` | Chup/Lens | SwiftUI trong `NSPanel` riêng (bấm được cả khi khung ghim). |
| `LensWatcher` | Chup/Lens | Chụp lại vùng theo chu kỳ khi ghim (`SCScreenshotManager` với `sourceRect`, ảnh nhỏ), `captureFull` cho ảnh nét. |
| `CaptureEngine` (sửa) | Chup/Capture | `captureRegion`, `regionFilter` (loại trừ cả app Chụp; không thấy app trong danh sách thì loại trừ theo cửa sổ). |
| `HotkeyService`, `MenuBarController`, `AppDelegate` (sửa) | Chup | Thêm hành động `.lens`, mục menu, nối vào `LensController`. |
| `SelectionController` (sửa) | Chup/Selection | Tham số `allowsWindowMode: Bool` (mặc định `true`); `false` thì Space không đổi chế độ. |
| `SettingsView` (sửa) | Chup/Settings | Dòng phím tắt trong tab Dịch. |

Vẽ khối dịch dùng chung hàm vẽ của `AnnotationRenderer` (ô nền + chữ theo `TextFit`) để giống trình chỉnh sửa; vạch nhấn và viền chọn chỉ vẽ trong `LensView`, không vào ảnh xuất của đợt B.

### 3.3 Hiệu năng

- Một lượt dịch (vùng cỡ nửa màn hình, chữ Anh) mục tiêu ≤ 1,5 giây sau khi thả chuột trên máy Apple Silicon, khi gói ngôn ngữ đã có (đo được 0,75–0,95 giây với 4 đoạn).
- Nhấn ⌘⇧2 là **nạp sẵn mô hình dịch** (cặp ngôn ngữ lần trước, chỉ khi gói đã cài) bằng một lượt dịch thử một chữ, trong lúc người dùng kéo chọn vùng. `TranslationHost` của khung nằm trong một cửa sổ 1×1 trong suốt riêng, đặt gần khung để hộp thoại tải gói hiện đúng chỗ.
- Dịch theo lô nhưng nhận từng kết quả (`TranslationSession.translate(batch:)`) để hiện dần.
- Khi ghim mà nội dung đứng yên: chỉ chụp ảnh nhỏ và so 64×64, không nhận chữ, không dịch; CPU trung bình < 3 % (đo được ~2 %).

## 4. Xử lý lỗi

| Tình huống | Hiện trên thanh công cụ |
|---|---|
| Không thấy chữ | "Không tìm thấy chữ" |
| Đã ở ngôn ngữ đích | "Đã là tiếng Việt" (tên ngôn ngữ đích) |
| Cặp ngôn ngữ không hỗ trợ | "Chưa hỗ trợ dịch từ Tiếng Nhật sang Tiếng Việt" |
| Thiếu gói ngôn ngữ | Hộp thoại tải của macOS. Huỷ thì "Cần tải gói ngôn ngữ" + nút "Quản lý gói…" |
| Một số đoạn lỗi | Giữ chữ gốc ở các đoạn đó; "Không dịch được N đoạn" |
| Chưa có quyền Ghi màn hình | Như ⌘⇧4 hiện tại |
| Đổi cấu hình màn hình khi đang mở hoặc ghim | Đóng khung |
| Ghim: chụp lại lỗi 3 lần liền | Dừng theo dõi, thanh báo "Không chụp được vùng này", giữ kết quả cũ |

## 5. Kiểm thử

### 5.0 Kiểm tra rủi ro trước (nhiệm vụ đầu tiên)

Trong bản Debug có sandbox:
- `TranslationHost` gắn trong `NSPanel` không kích hoạt vẫn dịch được; khi thiếu gói, hộp thoại tải của macOS **hiện được** từ panel này. Nếu không hiện: khi thiếu gói, mở một cửa sổ nhỏ thường (có tiêu đề "Tải gói ngôn ngữ") chứa `TranslationHost` để hộp thoại hiện ở đó, tải xong tự đóng và dịch tiếp.
- `SCScreenshotManager` với `sourceRect` chụp đúng vùng nhỏ và loại trừ được khung dịch.
- Panel mức `.statusBar` + `fullScreenAuxiliary` nổi trên một app toàn màn hình.

### 5.1 Test đơn vị (ChupCore, viết test trước)

- `ChangeDetector`: hai ảnh giống → không đổi; đổi một dòng chữ → đổi rồi đứng yên; đổi liên tục → vẫn đổi; nhiễu nhẹ (±1 mỗi kênh) → không đổi; một chữ ngắn đổi trong vùng 1440×840 → đổi.
- `TextBlockGrouper`: hàng cài đặt "Tên: giá trị" và nút xếp dọc tách khối; dòng gói ngắn của cùng câu vẫn gộp.
- `TranslationLayout.expandedDown`: chữ vừa thì giữ nguyên; chữ dài + nền dưới đồng màu → giãn đủ chiều cao; dừng trước khối kế tiếp; dừng ở mép ảnh; nền dưới có chữ → không giãn.
- `BackgroundSampler.isUniform`: nền trơn → đúng; có chữ → sai; vùng chạm mép không lỗi.
- `LensSelection`: kéo xuôi, kéo ngược, bấm một khối, bỏ chọn.
- `TranslationCache`: trúng, trượt, đẩy bỏ cũ nhất khi vượt 200, khoá phân biệt cặp ngôn ngữ.
- `KeyCombo.lens`: đúng mã phím và phím bổ trợ.

### 5.2 Tự kiểm thử trên app (bản Debug)

- `CHUP_SELFTEST=lens`: mở một cửa sổ mẫu có chữ tiếng Anh (tiêu đề, đoạn ba dòng, hai hàng cài đặt, hai nút), chạy dịch trực tiếp trên vùng của nó mà không cần kéo; chụp màn hình để so. `CHUP_SELFTEST_LENS_BG=dark` cho nền tối kiểu game. `CHUP_SELFTEST=lens-select` mở chọn vùng thật.
- `CHUP_SELFTEST_LENS=hover|select|option`: giả lập rê chuột lên khối thứ hai / bôi đen khối 1–2 / giữ ⌥.
- `CHUP_SELFTEST_LENS=pin`: ghim, đổi chữ trong cửa sổ mẫu sau 2 giây, ghi log thời điểm phát hiện đổi và thời điểm dịch xong.
- `CHUP_SELFTEST_APPEARANCE=dark|light`: ép giao diện cho thanh công cụ để chụp cả hai.

### 5.3 Nghiệm thu thủ công

- [ ] ⌘⇧2 trên một trang web tiếng Anh: bản dịch hiện tại chỗ, đọc được, có vạch nhấn
- [ ] Đoạn văn dài: một khối mỗi đoạn, chữ không quá nhỏ
- [ ] Rê chuột thấy chữ gốc; bôi đen 2 đoạn chuyển về gốc; giữ ⌥ thấy toàn bộ gốc
- [ ] Copy, Copy gốc, ⌘C ra đúng chữ
- [ ] Esc / bấm ra ngoài đóng khung
- [ ] Máy ở giao diện Sáng rồi Tối: thanh công cụ đổi theo, khối dịch vẫn hợp màu nền
- [ ] Ghim trên một game hoặc app có chữ đổi: tự dịch lại, bấm xuyên qua khung được, CPU thấp khi đứng yên
- [ ] Ghim trên app toàn màn hình: khung vẫn nổi
- [ ] Tắt Wi-Fi (đã có gói): vẫn dịch được
- [ ] `./scripts/build-app.sh` in "verify-security: đạt", vẫn đúng 4 entitlement

## 6. Ngoài phạm vi

- Bôi đen theo từng câu hoặc từng chữ (bản dịch không khớp từng chữ với bản gốc).
- Kiểu bảng dịch cạnh vùng chọn và kiểu phụ đề riêng; tuỳ chọn "Độ nổi bật".
- Đổi phím tắt trong Cài đặt.
- Dịch chữ dọc, chữ viết tay; đọc to bản dịch.
- Lưu kết quả dịch trực tiếp vào lịch sử (dùng ⌘⇧4 rồi nút Dịch của đợt B nếu cần lưu).
