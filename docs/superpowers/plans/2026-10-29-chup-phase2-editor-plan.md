# Kế hoạch triển khai — Chụp, Giai đoạn 2 (Trình chỉnh sửa)

- Spec: [`../specs/2026-10-29-chup-phase2-editor-design.md`](../specs/2026-10-29-chup-phase2-editor-design.md)
- Ngày: 2026-10-29
- Cách làm: như Giai đoạn 1. Mỗi nhiệm vụ nhỏ, xong là build/test được và có một commit riêng. Khối logic thuần trong `ChupCore` làm theo TDD: viết test → chạy thấy đỏ → viết mã → chạy thấy xanh → commit.

## Quy ước chung

**Lệnh** (chạy tại `~/ios-projects-lab/Chup`):

```bash
./scripts/test.sh                # xcodegen + test ChupCore, chỉ in tóm tắt
./scripts/build-app.sh           # Release có ký + verify-security
./scripts/build-debug-test.sh    # bản Debug có ký để tự kiểm thử (cờ CHUP_SELFTEST*)
```

**Hệ toạ độ** — nguồn gốc của hầu hết lỗi, nên cố định từ đầu:

| Không gian | Gốc | Đơn vị | Dùng cho |
|---|---|---|---|
| Nguồn (source) | trên-trái ảnh gốc | pixel ảnh gốc | Mọi toạ độ lưu trong `Annotation` |
| Đầu ra (output) | trên-trái ảnh sau cắt/xoay/lật | pixel | Kích thước file xuất, hiển thị khi không ở công cụ Cắt |
| View | dưới-trái `CanvasView` (AppKit) | điểm | Sự kiện chuột |

Nét vẽ **luôn lưu ở toạ độ nguồn**. Cắt/xoay/lật chỉ là phép biến đổi từ nguồn sang đầu ra lúc vẽ và lúc xuất, nên nét vẽ tự đi theo ảnh và không bao giờ phải sửa toạ độ khi cắt hay xoay.

**Hiệu năng (bài học Giai đoạn 1):** không bao giờ vẽ lại cả ảnh 5K mỗi lần di chuột. `CanvasView` lưu đệm "ảnh nền + các nét đã xong" thành một `CGImage`; mỗi sự kiện chuột chỉ vẽ nét đang vẽ dở, khung chọn và tay nắm lên trên. Ảnh đệm chỉ dựng lại khi tài liệu đổi (kết thúc một nét, hoàn tác, đổi thuộc tính).

**Commit:** `feat(editor-core): …`, `feat(editor): …`, kết thúc bằng dòng `Co-Authored-By`.

---

## Nhiệm vụ 1 — Mô hình nét vẽ `Annotation` (TDD)

`ChupCore/Annotation.swift`

```swift
import CoreGraphics

/// Màu RGBA 0…1, mã hoá JSON thành mảng [r, g, b, a].
public struct RGBA: Codable, Hashable, Sendable {
    public var r, g, b, a: Double
    public static let red = RGBA(r: 1, g: 0.23, b: 0.19, a: 1)
    public static let yellow = RGBA(r: 1, g: 0.8, b: 0, a: 1)
    public static let green = RGBA(r: 0.2, g: 0.78, b: 0.35, a: 1)
    public static let blue = RGBA(r: 0, g: 0.48, b: 1, a: 1)
    public static let white = RGBA(r: 1, g: 1, b: 1, a: 1)
    public var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}

public enum TextBackground: String, Codable, Sendable { case none, solid, outline }
public enum RedactMode: String, Codable, Sendable { case pixelate, blur, solid }

public struct AnnotationStyle: Codable, Hashable, Sendable {
    public var color: RGBA = .red
    public var width: Double = 6
    public var shadow = true
    public var filled = false
    public var cornerRadius: Double = 0
    public var fontSize: Double = 28
    public var textBackground: TextBackground = .none
    public var redactMode: RedactMode = .pixelate
}

public struct Annotation: Hashable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable {
        case arrow(from: CGPoint, to: CGPoint)
        case line(from: CGPoint, to: CGPoint)
        case rect(CGRect)
        case ellipse(CGRect)
        case pen([CGPoint])
        case highlight([CGPoint])
        case text(origin: CGPoint, string: String)      // origin = góc trên-trái ô chữ
        case counter(center: CGPoint, number: Int)
        case redact(CGRect)
        case unknown(JSONValue)                          // loại từ phiên bản sau: giữ nguyên dạng thô
    }
    public var id: UUID
    public var kind: Kind
    public var style: AnnotationStyle
}
```

`ChupCore/JSONValue.swift`: `enum JSONValue: Codable, Hashable, Sendable { case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue]) }`. Dùng để giữ nguyên nét có `type` lạ.

`Annotation: Codable` viết tay: một object phẳng `{ "type": "arrow", "id": "…", "from": [x,y], "to": [x,y], "style": {…} }`. Điểm mã hoá thành `[x, y]`, khung thành `[x, y, w, h]`. Khi giải mã, `type` không biết thì giải mã cả object thành `JSONValue` và đặt `kind = .unknown(raw)`. Khi mã hoá `.unknown`, ghi lại nguyên `raw`.

**Test** `ChupCoreTests/AnnotationCodingTests.swift`:
- Mỗi loại trong 9 loại: mã hoá rồi giải mã ra đúng giá trị ban đầu.
- JSON của mũi tên có đúng các khoá `type/id/from/to/style` và `from` là mảng 2 số.
- `{"type":"spotlight","id":"…","rect":[1,2,3,4],"style":{…},"extra":true}` giải mã thành `.unknown`, mã hoá lại ra JSON tương đương (so bằng `JSONSerialization` sau khi sắp khoá).
- `RGBA` mã hoá thành `[1, 0.23, 0.19, 1]`.
- `AnnotationStyle` thiếu khoá (ví dụ chỉ có `color`, `width`) vẫn giải mã được với giá trị mặc định cho các khoá còn lại (`decodeIfPresent`).

**Commit:** `feat(editor-core): mô hình nét vẽ và mã hoá JSON giữ được loại lạ`

---

## Nhiệm vụ 2 — `AnnotationDocument` và `DocumentTransform` (TDD)

`ChupCore/AnnotationDocument.swift`

```swift
public enum Rotation: Int, Codable, Sendable { case r0 = 0, r90 = 90, r180 = 180, r270 = 270 }

public struct AnnotationDocument: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version = currentVersion
    public var historyID: UUID
    public var canvasSize: CGSize          // kích thước pixel ảnh gốc, mã hoá [w, h]
    public var crop: CGRect?               // toạ độ nguồn; nil = cả ảnh
    public var rotation: Rotation = .r0    // theo chiều kim đồng hồ
    public var flipH = false
    public var flipV = false
    public var annotations: [Annotation] = []

    public enum DecodeError: Error, Equatable { case unsupportedVersion(Int) }
    public static func decode(_ data: Data) throws -> AnnotationDocument   // ném unsupportedVersion khi version > currentVersion
    public func encoded() throws -> Data                                     // prettyPrinted + sortedKeys
}
```

`ChupCore/DocumentTransform.swift`: phép biến đổi nguồn ↔ đầu ra theo thứ tự **cắt → xoay → lật**.

```swift
public struct DocumentTransform: Sendable {
    public init(canvasSize: CGSize, crop: CGRect?, rotation: Rotation, flipH: Bool, flipV: Bool)
    public var outputSize: CGSize
    public func toOutput(_ p: CGPoint) -> CGPoint
    public func toSource(_ p: CGPoint) -> CGPoint
    /// Ma trận dùng cho CGContext khi vẽ nguồn sang đầu ra (gốc trên-trái).
    public var affine: CGAffineTransform
}
```

**Test** `DocumentTests.swift`, `DocumentTransformTests.swift`:
- Tài liệu đủ trường mã hoá rồi giải mã bằng nhau; `version: 2` ném `.unsupportedVersion(2)`.
- Không cắt/xoay: `outputSize == canvasSize`, `toOutput` là đồng nhất.
- Cắt `(100, 50, 400, 300)`: `outputSize == 400×300`, `toOutput((100, 50)) == (0, 0)`.
- Xoay 90° ảnh 400×300: `outputSize == 300×400`; góc trên-trái nguồn `(0,0)` → `(300, 0)`; góc dưới-trái nguồn `(0, 300)` → `(0, 0)`.
- Xoay 180° và 270°; lật ngang `(10, 20)` trên ảnh rộng 400 → `(390, 20)`.
- Với mọi tổ hợp (4 góc xoay × lật ngang/dọc × có/không cắt), `toSource(toOutput(p)) == p` (sai số 1e-9) cho một lưới điểm.
- `affine` áp lên một điểm cho cùng kết quả với `toOutput`.

**Commit:** `feat(editor-core): tài liệu chú thích và phép biến đổi cắt/xoay/lật`

---

## Nhiệm vụ 3 — `AnnotationGeometry`: khung bao và hit-test (TDD)

`ChupCore/AnnotationGeometry.swift`

```swift
public enum AnnotationGeometry {
    /// Khung bao ở toạ độ nguồn, đã tính độ dày nét và đầu mũi tên.
    public static func bounds(of a: Annotation) -> CGRect
    /// Nét trên cùng (cuối mảng) trúng điểm; dung sai = max(6, width/2 + 3) pixel nguồn.
    public static func hitTest(_ p: CGPoint, in annotations: [Annotation], scale: CGFloat = 1) -> UUID?
    static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat
}
```

- Mũi tên, đường thẳng: khoảng cách tới đoạn thẳng ≤ dung sai.
- Khung rỗng: trúng khi nằm trong khung nở ra theo dung sai **và** ngoài khung thu vào theo dung sai. Khung tô đặc (`filled`) trúng cả phần ruột.
- Elip rỗng: `|d − 1| ≤ dung sai / min(bán trục)`, với `d` là khoảng cách chuẩn hoá. Elip tô đặc: `d ≤ 1`.
- Bút, bút đánh dấu: khoảng cách tới đoạn gần nhất.
- Chữ: nằm trong khung chữ. Kích thước chữ lấy từ `TextLayout.size(string:fontSize:)` (CoreText, font hệ thống) — đặt trong `ChupCore/TextLayout.swift` để renderer dùng chung.
- Số thứ tự: trong hình tròn đường kính `fontSize * 1.6`.
- Vùng che: trong khung.
- `.unknown`: không bao giờ trúng.
- `scale` = số pixel nguồn trên một điểm màn hình, để dung sai tính theo điểm trên màn hình khi đang thu phóng.

**Test** `AnnotationGeometryTests.swift`: mỗi quy tắc trên một test trúng và một test trượt; hai nét chồng nhau thì trả nét sau; `distance` đúng khi hình chiếu rơi ngoài đoạn.

**Commit:** `feat(editor-core): khung bao và hit-test nét vẽ`

---

## Nhiệm vụ 4 — Tay nắm, đổi kích thước, khoá góc, đánh lại số (TDD)

Thêm vào `AnnotationGeometry`:

```swift
public enum Handle: Hashable, Sendable {
    case start, end                                        // mũi tên, đường thẳng
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left   // khung, elip, vùng che
}
public static func handles(of a: Annotation) -> [Handle: CGPoint]        // bút, chữ, số: rỗng (chỉ di chuyển)
public static func resizing(_ a: Annotation, handle: Handle, to p: CGPoint, constrain: Bool) -> Annotation
public static func moved(_ a: Annotation, by d: CGVector) -> Annotation
public static func snap45(from a: CGPoint, to b: CGPoint) -> CGPoint      // giữ độ dài, làm tròn góc về bội 45°
public static func square(from a: CGPoint, to b: CGPoint) -> CGRect       // ⇧ khi vẽ khung/elip
public static func renumbered(_ annotations: [Annotation]) -> [Annotation]  // số thứ tự 1…n theo thứ tự trong mảng
```

**Test** `HandleTests.swift`:
- Kéo tay nắm `bottomRight` của khung `(0,0,100,50)` tới `(150, 80)` → `(0,0,150,80)`; kéo `topLeft` qua quá góc đối diện → khung được chuẩn hoá (chiều rộng/cao dương).
- Kéo `top` chỉ đổi cạnh trên.
- `constrain: true` với tay nắm góc giữ tỉ lệ khung.
- `moved` dịch mọi điểm của bút đúng vector.
- `snap45((0,0), (100, 10))` → `(≈100.5, 0)`; `(70, 72)` → điểm trên đường chéo, cùng độ dài.
- `renumbered`: ba số `[1, 2, 3]` xoá số 2 → `[1, 2]`; các nét không phải số giữ nguyên.

**Commit:** `feat(editor-core): tay nắm, đổi kích thước, khoá góc 45°, đánh lại số`

---

## Nhiệm vụ 5 — `UndoStack`, `EditorTool`, `ViewportTransform` (TDD)

`ChupCore/UndoStack.swift`

```swift
public struct UndoStack<State: Equatable & Sendable>: Sendable {
    public init(_ initial: State, limit: Int = 100)
    public private(set) var current: State
    public var canUndo: Bool { get }
    public var canRedo: Bool { get }
    public mutating func push(_ state: State)     // bỏ qua nếu bằng current; xoá nhánh redo; giữ tối đa `limit`
    public mutating func undo()
    public mutating func redo()
}
```

`ChupCore/EditorTool.swift`: `enum EditorTool: String, CaseIterable, Sendable { case select, arrow, rect, ellipse, line, pen, highlight, text, counter, redact, crop }` với `shortcut: Character` (V A R O L P H T N B C), `init?(shortcut:)` không phân biệt hoa/thường, `defaultStyle: AnnotationStyle` (bút đánh dấu: vàng, width 20; chữ: fontSize 28; số: đỏ, fontSize 22).

`ChupCore/ViewportTransform.swift`: ánh xạ đầu ra ↔ view.

```swift
public struct ViewportTransform: Equatable, Sendable {
    public var zoom: CGFloat            // điểm màn hình trên một pixel đầu ra
    public var offset: CGPoint          // vị trí góc trên-trái ảnh trong view (điểm, gốc dưới-trái view)
    public static func fit(image: CGSize, in view: CGSize, padding: CGFloat = 24, maxZoom: CGFloat) -> ViewportTransform
    public func toView(_ p: CGPoint, viewHeight: CGFloat) -> CGPoint      // p: pixel đầu ra (gốc trên-trái)
    public func toImage(_ v: CGPoint, viewHeight: CGFloat) -> CGPoint
    public func zoomed(by factor: CGFloat, around anchor: CGPoint, viewHeight: CGFloat) -> ViewportTransform  // điểm dưới con trỏ đứng yên
}
```
`maxZoom` cho `fit` = `1 / backingScaleFactor` để ảnh Retina mặc định hiện ở 100% điểm, không phóng to ảnh nhỏ.

**Test**:
- `UndoStack`: push/undo/redo; push sau undo xoá redo; push trùng bị bỏ qua; vượt `limit` thì bỏ trạng thái cũ nhất nhưng vẫn undo được `limit - 1` lần.
- `EditorTool(shortcut: "a") == .arrow`, `"V"` → `.select`, `"z"` → `nil`; 11 phím tắt không trùng nhau.
- `ViewportTransform`: `fit` ảnh 2000×1000 vào view 1000×600 có padding 24 cho zoom `(1000-48)/2000`; `toImage(toView(p)) == p`; `zoomed(by: 2, around: a)` giữ `toImage(a)` không đổi.

**Commit:** `feat(editor-core): hoàn tác, danh sách công cụ, ánh xạ thu phóng`

---

## Nhiệm vụ 6 — `AnnotationRenderer`: hình, chữ, số (TDD với kiểm tra pixel)

`ChupCore/AnnotationRenderer.swift`

```swift
public final class AnnotationRenderer: @unchecked Sendable {
    public init()
    /// Ảnh đầu ra đầy đủ: nền + vùng che + nét vẽ, rồi cắt/xoay/lật.
    public func render(_ doc: AnnotationDocument, base: CGImage) -> CGImage?
    /// Vẽ ở toạ độ nguồn lên context đã được đặt gốc trên-trái (dùng cho canvas).
    public func draw(_ annotations: [Annotation], base: CGImage, in ctx: CGContext)
    public func draw(_ a: Annotation, in ctx: CGContext)                    // một nét, dùng cho nét đang vẽ dở
}
```

- Context đầu ra: sRGB, RGBA 8 bit, gốc trên-trái (`translateBy(0, h)` + `scaleBy(1, -1)`), áp `DocumentTransform.affine`.
- Bóng đổ khi `style.shadow`: `setShadow(offset: (0, 2), blur: 6, color: đen 35%)` cho mũi tên, khung, elip, đường thẳng, chữ.
- Mũi tên: đầu tam giác tô đặc, dài `max(width * 4, 16)`, rộng `0.8 ×` chiều dài; thân dừng ở đáy đầu mũi tên để không lòi ra.
- Bút: đường cong Catmull-Rom qua các điểm, `lineCap/lineJoin = .round`.
- Bút đánh dấu: màu với alpha 0.4, `setBlendMode(.multiply)`, `lineCap = .square`.
- Chữ: `CTFramesetter` với `CTFontCreateUIFontForLanguage(.system, fontSize, nil)`; nền `solid` = hình chữ nhật bo góc màu nét + chữ trắng hoặc đen theo độ sáng; `outline` = chữ có viền đen 2 px.
- Số: hình tròn màu nét, số trắng ở giữa.
- Thứ tự vẽ: ảnh nền → mọi vùng che (Nhiệm vụ 7) → các nét khác theo thứ tự mảng. `.unknown` không vẽ.

**Test** `AnnotationRendererTests.swift` (ảnh nền xám 50% 400×300, đọc pixel bằng `CGContext` dữ liệu thô):
- Khung đỏ rỗng width 6 tại `(100,100,100,60)`: pixel `(100, 130)` đỏ; pixel `(150, 130)` vẫn xám.
- Khung tô đặc: pixel tâm đỏ.
- Mũi tên: pixel giữa thân đỏ; pixel ngoài khung bao xám.
- Số `1`: pixel tâm trắng (chữ số) hoặc đỏ, viền ngoài đường kính là xám.
- `render` với cắt `(100,100,100,60)` cho ảnh 100×60; xoay 90° ảnh 400×300 cho ảnh 300×400.
- Bút đánh dấu trên nền trắng: pixel ra vàng nhạt (không phải vàng đặc).

**Commit:** `feat(editor-core): bộ vẽ Core Graphics cho nét vẽ, chữ và số`

---

## Nhiệm vụ 7 — Vùng che thông tin (TDD với kiểm tra pixel)

Trong `AnnotationRenderer`:
- `pixelate`: `CIPixellate` với `inputScale = max(12, min(w, h) / 20)`, tâm đặt ở góc vùng để lưới ô thẳng hàng với vùng; cắt đúng vùng.
- `blur`: `CIAffineClamp` → `CIGaussianBlur` bán kính 24 → cắt đúng vùng (tránh viền trong suốt).
- `solid`: tô hình chữ nhật màu `style.color` (mặc định đen khi tạo bằng công cụ B).
- Luôn tính từ **ảnh gốc** `base`, không từ ảnh đã có nét vẽ.
- Bộ đệm `[RedactKey: CGImage]` với `RedactKey(rect, mode, baseIdentity)`; dùng một `CIContext` dùng chung, không dùng GPU cache ngoài giới hạn (giới hạn 32 mục, bỏ mục cũ nhất).

**Test** `RedactionTests.swift`, ảnh nền là bàn cờ đen/trắng ô 2 px:
- `solid` đen: mọi pixel trong vùng đen.
- `pixelate`: trong một ô 12×12 mọi pixel cùng màu; ảnh ra khác ảnh gốc trong vùng; pixel ngoài vùng giữ nguyên.
- `blur`: độ lệch chuẩn độ sáng trong vùng < 10% so với ảnh gốc; ngoài vùng giữ nguyên.
- Hai lần `render` cùng tài liệu chỉ tính bộ lọc một lần (đếm qua biến đếm nội bộ `redactComputeCount`, `internal` để test đọc được).

**Commit:** `feat(editor-core): che thông tin pixelate/làm mờ/che đen, có bộ đệm`

---

## Nhiệm vụ 8 — `HistoryStore` lưu tài liệu và bản đã sửa (TDD)

- `HistoryItem`: đổi `pixelWidth`, `pixelHeight` sang `var`; thêm `public var editedAt: Date?` (synthesized `Codable` dùng `decodeIfPresent`, chỉ mục cũ vẫn đọc được — có test).
- Thêm vào `HistoryStore`:

```swift
public enum DocumentLoad: Equatable, Sendable { case none, loaded(AnnotationDocument), corrupt, unsupported(Int) }
public func annotationsURL(for id: UUID) -> URL                    // <id>.annotations.json
public func loadDocument(for id: UUID) -> DocumentLoad              // corrupt: đổi tên file thành <id>.annotations.corrupt-<yyyyMMdd-HHmmss>.json
public func saveEdited(id: UUID, rendered: CGImage, document: AnnotationDocument, exportedURL: URL?) throws
```
- `saveEdited`: ghi JSON nguyên tử; dựng lại `<id>-thumb.png` từ `rendered`; cập nhật `pixelWidth/Height` theo `rendered`, `editedAt = now()` (làm tròn giây), `exportedPath` nếu truyền vào; lưu chỉ mục. **Không đụng** `<id>.png`.
- `remove`/`removeAll` xoá thêm `<id>.annotations.json`.

**Test** bổ sung vào `HistoryStoreTests.swift`:
- `saveEdited` không đổi byte của `<id>.png`; JSON đọc lại bằng `loadDocument` ra `.loaded` bằng tài liệu đã ghi.
- Ảnh đã sửa 100×60 → mục có kích thước 100×60, `editedAt` đúng đồng hồ giả, ảnh thu nhỏ có kích thước mới.
- `loadDocument` khi chưa có file → `.none`; ghi `"{hỏng"` → `.corrupt` và có file `.corrupt-*.json`; `version: 9` → `.unsupported(9)` và file **không** bị đổi tên.
- Chỉ mục cũ không có `editedAt` vẫn đọc được.
- `remove` xoá JSON.

**Commit:** `feat(editor-core): lịch sử lưu nét vẽ và ảnh đã sửa, giữ nguyên ảnh gốc`

---

## Nhiệm vụ 9 — `Preferences` cho trình chỉnh sửa (TDD)

Thêm:
- `openEditorAfterCapture: Bool` (mặc định `false`)
- `annotationShadow: Bool` (mặc định `true`)
- `func style(for tool: EditorTool) -> AnnotationStyle` / `func setStyle(_:for:)`: lưu JSON trong khoá `style.<tool>`; chưa có thì trả `tool.defaultStyle`; dữ liệu hỏng thì trả mặc định.

**Test**: giá trị mặc định; lưu rồi đọc lại trên `Preferences` mới; dữ liệu rác trong `style.arrow` trả `EditorTool.arrow.defaultStyle`.

**Commit:** `feat(core): tuỳ chọn trình chỉnh sửa và nhớ kiểu nét theo công cụ`

---

## Nhiệm vụ 10 — Khung cửa sổ chỉnh sửa và mở từ thẻ

**Files:** `Chup/Editor/EditorState.swift`, `EditorWindowController.swift`, `EditorCoordinator.swift`.

- `EditorState` (`@MainActor @Observable`): `document`, `undo: UndoStack<AnnotationDocument>`, `tool: EditorTool`, `selection: UUID?`, `style: AnnotationStyle` (của công cụ hiện tại), `isDirty`, `base: CGImage`, `item: HistoryItem`, `saveError: String?`. Hàm `commit(_ doc:)` = gán + `undo.push` + `isDirty = true`. `selectTool(_:)` đổi công cụ và nạp `prefs.style(for:)`.
- `EditorCoordinator` (`@MainActor`): `open(item:)` giữ `[UUID: EditorWindowController]`; đã mở thì `makeKeyAndOrderFront`. Nạp ảnh gốc từ `history.imageURL(for:)` (không có → `NSAlert` "Ảnh gốc không còn"). Nạp tài liệu bằng `loadDocument`: `.corrupt` → tài liệu trống + thông báo "Không đọc được nét vẽ cũ"; `.unsupported` → mở chỉ xem (thanh công cụ tắt, nút Lưu ẩn).
- `EditorWindowController`: `NSWindow` có tiêu đề là tên file, `styleMask [.titled, .closable, .miniaturizable, .resizable]`, `contentMinSize 640×420`, kích thước ban đầu vừa ảnh tối đa 85% `visibleFrame` màn hình có con trỏ. `NSApp.activate()` khi mở. Nội dung tạm thời: `NSImageView` hiện ảnh gốc (thay bằng canvas ở Nhiệm vụ 11).
- **Thẻ ở góc** (`ThumbnailCardView`): thêm nút **Chỉnh sửa** khi rê chuột và `onTapGesture` trên ảnh → `actions.edit`. `QuickOverlayController` nhận `onEdit: (HistoryItem) -> Void`; thẻ không có `item` (lịch sử lỗi) thì không hiện nút. Bấm thì đóng thẻ.
- `AppDelegate`: tạo `EditorCoordinator`; `coordinator.onCaptured` mở thẳng trình chỉnh sửa khi `prefs.openEditorAfterCapture` và có `item`, ngược lại hiện thẻ.
- **Tự kiểm thử (Debug):** `CHUP_SELFTEST=editor` tạo ảnh mẫu 1600×1000 (dải màu + chữ), thêm vào lịch sử, mở trình chỉnh sửa.

**Kiểm chứng:** chụp → bấm ảnh trên thẻ → cửa sổ mở đúng ảnh; bấm lần nữa từ thẻ khác cùng ảnh không mở cửa sổ thứ hai; `CHUP_SELFTEST=editor` mở được.

**Commit:** `feat(editor): cửa sổ chỉnh sửa, mở từ thẻ ở góc`

---

## Nhiệm vụ 11 — `CanvasView`: hiển thị, thu phóng, lưu đệm

**Files:** `Chup/Editor/CanvasView.swift`, `CanvasRenderCache.swift`.

- `CanvasView: NSView` (layer-backed, `wantsUpdateLayer = false`, vẽ trong `draw(_:)`), giữ `ViewportTransform`.
- `CanvasRenderCache`: dựng `CGImage` ở **kích thước đầu ra** gồm nền + vùng che + mọi nét đã xong, **trừ** nét đang được kéo/sửa (để khỏi vẽ trùng). Dựng lại khi `document` đổi hoặc nét đang thao tác đổi; dựng ngoài luồng chính bằng `Task.detached` khi ảnh lớn hơn 8 MP, trong lúc chờ vẫn hiện bản đệm cũ.
- `draw(_:)`: vẽ ảnh đệm theo viewport (`interpolationQuality = .high` khi zoom < 1, `.none` khi zoom ≥ 2), rồi vẽ nét đang thao tác bằng `renderer.draw(_:in:)` với ma trận nguồn → đầu ra → view, rồi khung chọn và tay nắm (vuông trắng 8 điểm, viền xanh, kích thước không đổi khi thu phóng).
- Thu phóng: ⌘+ / ⌘− / ⌘0 (`fit`), `magnify(with:)`, cuộn hai ngón để di chuyển, giữ Space + kéo để di chuyển (con trỏ bàn tay). Khi cửa sổ đổi kích thước mà đang ở chế độ vừa cửa sổ thì `fit` lại.
- Nền ngoài ảnh: `NSColor.windowBackgroundColor`; ảnh có viền mảnh.

**Kiểm chứng:** ảnh 5K mở vừa cửa sổ; thu phóng mượt; Instruments Time Profiler khi rê chuột không có `CGContextDrawImage` của ảnh toàn cỡ trong mỗi khung hình (chỉ có khi tài liệu đổi).

**Commit:** `feat(editor): canvas có thu phóng và bộ đệm ảnh`

---

## Nhiệm vụ 12 — Công cụ vẽ: mũi tên, khung, elip, đường thẳng, bút, đánh dấu, số, che

**File:** `Chup/Editor/CanvasInteraction.swift` (extension của `CanvasView`).

- `mouseDown` → đổi điểm view → đầu ra (`ViewportTransform.toImage`) → nguồn (`DocumentTransform.toSource`). Tạo `pending: Annotation` theo công cụ, kiểu nét lấy từ `state.style` (áp `prefs.annotationShadow`).
- `mouseDragged`: cập nhật `pending`; ⇧ → `snap45` (mũi tên, đường thẳng), kẻ ngang (bút đánh dấu: giữ y của điểm đầu, chỉ còn 2 điểm) hoặc `square` (khung, elip, che). Bút: bỏ điểm cách điểm trước < 1 pixel nguồn.
- `mouseUp`: nét quá nhỏ (khung bao < 3 pixel cả hai chiều, trừ số thứ tự) thì bỏ; ngược lại `state.commit` thêm nét và **chọn** nét đó (để đổi màu ngay).
- Số thứ tự: một cú bấm đặt số `max(số hiện có) + 1`.
- Che: tạo với `redactMode` hiện tại; chế độ `solid` mặc định màu đen.
- Esc khi đang kéo: huỷ `pending`.
- Con trỏ: chữ thập cho công cụ vẽ.

**Kiểm chứng:** vẽ từng công cụ trên ảnh mẫu; ⇧ khoá đúng; ⌘Z xoá nét vừa vẽ.

**Commit:** `feat(editor): các công cụ vẽ hình, bút, số thứ tự và che thông tin`

---

## Nhiệm vụ 13 — Công cụ Chọn: chọn, kéo, đổi kích thước, xoá, nhân đôi

- `mouseDown` với công cụ Chọn (hoặc giữ ⌘ ở bất kỳ công cụ vẽ nào): trúng tay nắm của nét đang chọn → chế độ đổi kích thước; trúng nét (`hitTest` với `scale` theo zoom) → chọn + chế độ di chuyển; trượt → bỏ chọn.
- Kéo: tạo bản tạm bằng `moved`/`resizing` (giữ ⇧ = `constrain`); `mouseUp` → một `commit` duy nhất (một bước hoàn tác cho cả cú kéo).
- ⌫ xoá nét đang chọn (sau đó `renumbered`); ⌘D nhân đôi lệch `(+16, +16)`; phím mũi tên dịch 1 pixel nguồn, ⇧ dịch 10.
- Đổi thuộc tính ở thanh dưới khi có nét đang chọn → sửa nét đó (một `commit`) **và** lưu làm kiểu mặc định của công cụ tương ứng.
- Con trỏ: mũi tên; trên tay nắm là con trỏ đổi kích thước tương ứng.

**Commit:** `feat(editor): chọn, di chuyển, đổi kích thước, xoá và nhân đôi nét vẽ`

---

## Nhiệm vụ 14 — Công cụ Chữ

**File:** `Chup/Editor/TextEditingController.swift`.

- Bấm với công cụ Chữ (hoặc nhấp đúp vào chữ có sẵn ở bất kỳ công cụ nào): đặt một `NSTextView` không viền, nền trong suốt, font hệ thống cỡ `fontSize × zoom`, màu nét, tại vị trí view tương ứng. Nét chữ đang sửa bị ẩn khỏi bộ đệm trong lúc gõ.
- Bộ gõ tiếng Việt hoạt động vì đây là `NSTextView` thật (có `inputContext`); phím một chữ của công cụ **không** được xử lý khi text view là first responder.
- Kết thúc khi Esc, bấm ra ngoài, hoặc đổi công cụ: chuỗi rỗng → xoá nét (nếu là nét cũ) hoặc bỏ; ngược lại `commit`. Enter xuống dòng; ⌘Enter kết thúc.
- Khi thu phóng trong lúc gõ: kết thúc gõ trước.

**Kiểm chứng:** gõ "Lỗi đăng nhập ở màn hình Cài đặt" bằng Telex; nhấp đúp sửa lại; ảnh xuất ra có đúng dấu.

**Commit:** `feat(editor): công cụ chữ, gõ được tiếng Việt`

---

## Nhiệm vụ 15 — Cắt, xoay, lật

**File:** `Chup/Editor/CropInteraction.swift`.

- Khi chọn công cụ Cắt: canvas hiển thị **toàn bộ ảnh nguồn sau xoay/lật nhưng chưa cắt**, phần ngoài khung cắt phủ tối 50%, khung cắt có 8 tay nắm và lưới 3×3 mờ. Tỉ lệ: tự do / 1:1 / 4:3 / 16:9 (thanh dưới); đổi tỉ lệ thì co khung về giữa.
- Enter áp dụng (`commit` với `crop` mới), Esc huỷ và quay lại công cụ trước. Khung phủ cả ảnh coi như `crop = nil`.
- Thanh dưới khi đang ở công cụ Cắt có: xoay trái, xoay phải, lật ngang, lật dọc — mỗi nút là một `commit` và áp dụng ngay.
- Sau khi cắt/xoay, viewport `fit` lại.

**Kiểm chứng:** vẽ mũi tên, cắt 16:9, xoay phải: mũi tên vẫn chỉ đúng chỗ; ⌘Z từng bước trở lại như cũ.

**Commit:** `feat(editor): cắt theo tỉ lệ, xoay và lật`

---

## Nhiệm vụ 16 — Thanh công cụ, thanh dưới, phím tắt

**Files:** `Chup/Editor/EditorToolbar.swift`, `EditorBottomBar.swift`, `ColorSwatches.swift` (SwiftUI trong `NSHostingView`, đặt trong `NSStackView` dọc với canvas ở giữa).

- Thanh trên: 11 nút công cụ (SF Symbols: `cursorarrow`, `arrow.up.right`, `rectangle`, `circle`, `line.diagonal`, `pencil.tip`, `highlighter`, `textformat`, `1.circle`, `eye.slash`, `crop`), tooltip "Mũi tên (A)"…; bên phải hoàn tác/làm lại (mờ khi không dùng được).
- Thanh dưới trái, theo công cụ/nét đang chọn: 5 màu nhanh + `ColorPicker`; thanh trượt độ dày (2–24); khung: viền/tô đặc, bo góc; chữ: cỡ chữ (14–96), nền; số: cỡ; che: pixelate/làm mờ/che đen; cắt: tỉ lệ, xoay, lật.
- Thanh dưới phải: nút **Kéo** (Nhiệm vụ 17), **Copy**, **Lưu** (nút chính).
- Phím: một chữ chọn công cụ (bỏ qua khi đang gõ chữ hoặc có phím bổ trợ); ⌘Z/⇧⌘Z; ⌘C/⌘S; ⌫; ⌘D; mũi tên. Đặt trong `CanvasView.keyDown` và `performKeyEquivalent`, không dùng menu chính (app là `LSUIElement` nên không có menu bar).

**Commit:** `feat(editor): thanh công cụ, thanh thuộc tính và phím tắt`

---

## Nhiệm vụ 17 — Lưu, Copy, Kéo, đóng khi chưa lưu

**File:** `Chup/Editor/EditorSaver.swift`.

- `save()`:
  1. `renderer.render(document, base:)` → `CGImage`.
  2. Đích ghi: `item.exportedPath` nếu có, định dạng theo đuôi file (`png` → PNG, còn lại JPG); không có thì tạo tên mới bằng `FileNamer` trong thư mục lưu hiện tại theo `prefs.format`.
  3. Ghi nguyên tử trong `FolderAccess.withAccess`. Lỗi → `state.saveError` (dải đỏ + "Chọn thư mục khác", chọn xong thì lưu lại vào thư mục mới) nhưng **vẫn** làm bước 4–5.
  4. Clipboard (PNG + TIFF) nếu `prefs.copyToClipboard`.
  5. `history.saveEdited(id:rendered:document:exportedURL:)`; `isDirty = false`.
- Copy (⌘C): chỉ clipboard, không ghi file.
- Nút **Kéo**: `NSView` là `NSDraggingSource`; kéo ra thì xuất ảnh hiện tại ra file tạm `NSTemporaryDirectory()/Chụp …png` rồi thả file đó (đúng ảnh đang thấy, kể cả khi chưa lưu).
- Đóng cửa sổ khi `isDirty`: sheet "Lưu thay đổi?" — Lưu / Không lưu / Huỷ (`windowShouldClose`).
- Thoát app (`applicationShouldTerminate`): lần lượt hỏi từng cửa sổ còn thay đổi; Huỷ ở bất kỳ cửa sổ nào thì `.terminateCancel`.
- Thẻ ở góc và (sau này) Lịch sử dùng ảnh thu nhỏ mới: `EditorCoordinator.onSaved(item)` để thẻ đang hiện của mục đó cập nhật ảnh.

**Kiểm chứng:** ⌘S ghi đè đúng file (`ls -l` thấy thời gian đổi, `<id>.png` trong container không đổi); đóng/mở lại vẫn sửa được nét; thư mục lưu chỉ đọc → dải đỏ, clipboard vẫn có ảnh; kéo vào Finder và Zalo.

**Commit:** `feat(editor): lưu đè có giữ nét vẽ, copy, kéo-thả, hỏi khi đóng`

---

## Nhiệm vụ 18 — Tự kiểm thử, README, nghiệm thu

- `CHUP_SELFTEST=editor-sample`: mở trình chỉnh sửa với tài liệu mẫu có đủ 11 công cụ (dựng trong `#if DEBUG`), để chụp màn hình so bằng mắt.
- README: mục "Trình chỉnh sửa" — bảng phím tắt, nơi lưu nét vẽ, cách che thông tin an toàn.
- Chạy toàn bộ danh sách nghiệm thu ở mục 6.4 của spec; ghi kết quả vào cuối spec.
- `./scripts/build-app.sh` đạt; `./scripts/test-verify-security.sh` vẫn chặn quyền mạng.

**Commit:** `docs: README trình chỉnh sửa; nghiệm thu Giai đoạn 2`

---

## Thứ tự và phụ thuộc

```
1 ─► 2 ─► 3 ─► 4 ─┐
          5 ──────┤
     2 ─► 6 ─► 7 ─┼─► 10 ─► 11 ─► 12 ─► 13 ─► 14 ─► 15 ─► 16 ─► 17 ─► 18
2 ─► 8 ───────────┤
5 ─► 9 ───────────┘
```

- Nhiệm vụ 1–9 là logic thuần trong `ChupCore`, có test, không cần chạy app.
- 3/4, 5, 6/7, 8, 9 độc lập với nhau sau khi xong 1–2 (9 cần `EditorTool` của 5).
- Từ 10 trở đi làm tuần tự vì cùng sửa các file của `Chup/Editor`.

## Rủi ro đã biết

| Rủi ro | Cách xử lý |
|---|---|
| Vẽ lại ảnh 5K mỗi lần di chuột gây giật (đã gặp ở Giai đoạn 1) | Bộ đệm nền + nét đã xong; chỉ vẽ nét đang thao tác; đo bằng Instruments ở Nhiệm vụ 11 |
| Bộ gõ tiếng Việt không chạy trong canvas tự vẽ | Dùng `NSTextView` thật làm ô gõ; không tự xử lý `keyDown` cho chữ |
| Phím một chữ chọn công cụ nuốt mất ký tự khi đang gõ | Chỉ xử lý khi first responder là `CanvasView` |
| Chữ đo bằng CoreText (hit-test, vẽ) lệch với `NSTextView` lúc gõ | Cùng font `CTFontCreateUIFontForLanguage(.system, …)` và cùng `lineFragmentPadding = 0`; so bằng mắt ở Nhiệm vụ 14 |
| `CIGaussianBlur` để lại viền trong suốt ở mép vùng che | `CIAffineClamp` trước khi làm mờ, cắt lại đúng vùng; có test |
| Làm mờ nhẹ có thể bị khôi phục | Mặc định pixelate; bán kính và cỡ ô cố định đủ lớn; ghi chú trong README |
| App `LSUIElement` không có menu bar nên ⌘Z/⌘C/⌘S không tự có | Tự bắt trong `performKeyEquivalent` của canvas và cửa sổ |
| Cửa sổ chỉnh sửa bị chụp lẫn khi chụp tiếp | Đã loại mọi cửa sổ của Chụp theo `windowNumber` từ Giai đoạn 1; kiểm lại ở nghiệm thu |
