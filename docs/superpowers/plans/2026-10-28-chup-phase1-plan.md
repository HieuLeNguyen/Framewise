# Kế hoạch triển khai — Chụp, Giai đoạn 1 (Lõi chụp)

- Spec: [`../specs/2026-10-28-chup-phase1-capture-core-design.md`](../specs/2026-10-28-chup-phase1-capture-core-design.md)
- Ngày: 2026-10-28
- Cách làm: mỗi nhiệm vụ nhỏ, xong là build/test được và có một commit riêng. Các khối logic thuần làm theo TDD: viết kiểm thử → chạy cho thấy đỏ → viết mã → chạy cho thấy xanh → commit.

## Quy ước chung

**Lệnh dùng xuyên suốt** (chạy tại `~/ios-projects-lab/Chup`):

```bash
# Sinh lại Xcode project sau khi thêm/bớt file hoặc sửa project.yml
xcodegen generate

# Chạy kiểm thử đơn vị (không cần ký, không cần quyền màn hình)
xcodebuild test -project Chup.xcodeproj -scheme Chup -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -quiet

# Build bản dùng thật: build Release, ký, chạy verify-security.sh
./scripts/build-app.sh
```

**Swift 6, chế độ concurrency đầy đủ.** Mọi lớp chạm tới AppKit / giao diện đều là `@MainActor`. `HistoryStore` là `actor`. Các kiểu logic khác trong `ChupCore` là `struct` / `enum` `Sendable`.

**Ngôn ngữ:** chú thích trong mã và giao diện bằng tiếng Việt; tên kiểu và hàm bằng tiếng Anh.

**Commit:** mỗi nhiệm vụ một commit, thông điệp dạng `feat(core): …`, `feat(capture): …`, `chore: …`, kết thúc bằng dòng `Co-Authored-By` theo quy ước của repo.

---

## Nhiệm vụ 1 — Dựng khung dự án

**Mục tiêu:** `xcodegen generate` chạy được, app chỉ hiện biểu tượng trên thanh menu và có nút Thoát, target kiểm thử chạy được (dù chưa có test).

**Tạo các file:**

`project.yml`
```yaml
name: Chup
options:
  bundleIdPrefix: com.nguyenvanhieu
  deploymentTarget:
    macOS: "15.0"
  createIntermediateGroups: true
settings:
  base:
    SWIFT_VERSION: "6.0"
    MACOSX_DEPLOYMENT_TARGET: "15.0"
    DEVELOPMENT_TEAM: 438RLR53H4
    ENABLE_HARDENED_RUNTIME: YES
    DEAD_CODE_STRIPPING: YES
targets:
  ChupCore:
    type: framework
    platform: macOS
    sources: [ChupCore]
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.nguyenvanhieu.ChupCore
        GENERATE_INFOPLIST_FILE: YES
        SKIP_INSTALL: YES
  Chup:
    type: application
    platform: macOS
    sources:
      - path: Chup
        excludes: ["Chup.entitlements"]
    dependencies:
      - target: ChupCore
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.nguyenvanhieu.Chup
        PRODUCT_NAME: Chup
        INFOPLIST_FILE: Chup/Resources/Info.plist
        CODE_SIGN_ENTITLEMENTS: Chup/Chup.entitlements
        CODE_SIGN_STYLE: Automatic
        ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
  ChupCoreTests:
    type: bundle.unit-test
    platform: macOS
    sources: [ChupCoreTests]
    dependencies:
      - target: ChupCore
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.nguyenvanhieu.ChupCoreTests
        GENERATE_INFOPLIST_FILE: YES
schemes:
  Chup:
    build:
      targets:
        Chup: all
        ChupCore: all
    test:
      targets: [ChupCoreTests]
```

`Chup/Chup.entitlements`: đúng 4 khoá, **không có khoá mạng**.
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key><true/>
    <key>com.apple.security.assets.pictures.read-write</key><true/>
    <key>com.apple.security.files.user-selected.read-write</key><true/>
    <key>com.apple.security.files.bookmarks.app-scope</key><true/>
</dict>
</plist>
```

`Chup/Resources/Info.plist`: `CFBundleDisplayName` = `Chụp`, `CFBundleName` = `Chụp`, `LSUIElement` = true, `CFBundleShortVersionString` = `0.1.0`, `CFBundleVersion` = `1`, `CFBundleExecutable` = `$(EXECUTABLE_NAME)`, `CFBundleIdentifier` = `$(PRODUCT_BUNDLE_IDENTIFIER)`, `CFBundlePackageType` = `APPL`, `LSMinimumSystemVersion` = `$(MACOSX_DEPLOYMENT_TARGET)`, `NSHumanReadableCopyright` = `© 2026 Nguyễn Văn Hiếu`.

`Chup/Resources/Assets.xcassets`: `AppIcon` để trống (thêm sau) và `Contents.json` gốc.

`Chup/App/ChupApp.swift`
```swift
import SwiftUI

@main
struct ChupApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Cửa sổ Cài đặt sẽ được thêm ở Nhiệm vụ 16
        Settings { EmptyView() }
    }
}
```

`Chup/App/AppDelegate.swift`
```swift
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBar: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBarController()
    }
}
```

`Chup/App/MenuBarController.swift`: tạo `NSStatusItem` với SF Symbol `camera.viewfinder`, menu gồm một mục "Thoát Chụp" (⌘Q). Các mục chụp sẽ được thêm ở Nhiệm vụ 12.

`ChupCore/ChupCore.swift`: `public enum ChupCore { public static let version = "0.1.0" }`. File này chỉ để framework có nội dung.

`ChupCoreTests/SmokeTests.swift`: một test `XCTAssertEqual(ChupCore.version, "0.1.0")`.

**Kiểm chứng:**
- [ ] `xcodegen generate` chạy không lỗi
- [ ] Lệnh test ở phần Quy ước chạy xanh (1 test)
- [ ] Mở `Chup.xcodeproj`, chạy scheme Chup: biểu tượng hiện trên thanh menu, Dock không có biểu tượng, "Thoát Chụp" hoạt động

**Commit:** `chore: dựng khung dự án Chụp (XcodeGen, sandbox, ChupCore)`

---

## Nhiệm vụ 2 — Script build và kiểm tra bảo mật

**Mục tiêu:** `./scripts/build-app.sh` tạo ra `build/Chụp.app` đã ký bằng chứng chỉ cố định, rồi `verify-security.sh` chạy qua. Có kiểm thử âm tính chứng minh script **bắt được** quyền mạng.

`scripts/build-app.sh`
```bash
#!/bin/bash
# Build Release, ký bằng chứng chỉ Apple Development cố định, kiểm tra bảo mật.
set -euo pipefail
cd "$(dirname "$0")/.."

# Keychain có nhiều chứng chỉ trùng tên nên phải ký theo SHA-1.
# Đổi bằng biến môi trường khi chứng chỉ hết hạn (hết hạn 2027-10-21).
SIGN_ID="${CHUP_SIGN_ID:-4B76E513F464FD685727AC0A5DE168588E6EE8C2}"
APP_NAME="Chụp.app"

xcodegen generate --quiet
xcodebuild -project Chup.xcodeproj -scheme Chup -configuration Release \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO -quiet build

rm -rf "build/$APP_NAME"
cp -R build/DerivedData/Build/Products/Release/Chup.app "build/$APP_NAME"

# Ký từ trong ra ngoài: framework trước, app sau (không dùng --deep).
codesign --force --options runtime --timestamp=none --sign "$SIGN_ID" \
  "build/$APP_NAME/Contents/Frameworks/ChupCore.framework"
codesign --force --options runtime --timestamp=none --sign "$SIGN_ID" \
  --entitlements Chup/Chup.entitlements "build/$APP_NAME"

./scripts/verify-security.sh "build/$APP_NAME"
echo "✔ Đã build: build/$APP_NAME"
```

`scripts/verify-security.sh`
```bash
#!/bin/bash
# Chặn bản build vi phạm ràng buộc bảo mật trong spec (mục 2). Trả mã lỗi khác 0 khi vi phạm.
set -euo pipefail
APP="${1:?Cách dùng: verify-security.sh <đường dẫn .app>}"
BIN="$APP/Contents/MacOS/Chup"
fail() { echo "✘ $1" >&2; exit 1; }

codesign --verify --strict "$APP" || fail "Chữ ký không hợp lệ"

ENT=$(codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -convert json -o - - 2>/dev/null || echo '{}')
ALLOWED='["com.apple.security.app-sandbox","com.apple.security.assets.pictures.read-write","com.apple.security.files.bookmarks.app-scope","com.apple.security.files.user-selected.read-write"]'
ACTUAL=$(echo "$ENT" | /usr/bin/python3 -I -c 'import json,sys; print(json.dumps(sorted(json.load(sys.stdin).keys())))')
[[ "$ACTUAL" == "$ALLOWED" ]] || fail "Entitlements khác danh sách cho phép: $ACTUAL"
echo "$ENT" | grep -q '"com.apple.security.app-sandbox":true' || fail "App Sandbox không bật"

codesign -d --verbose "$APP" 2>&1 | grep -q 'flags=.*runtime' || fail "Hardened Runtime không bật"

BAD=$(otool -L "$BIN" | tail -n +2 | awk '{print $1}' \
  | grep -vE '^(/System/Library/|/usr/lib/|@rpath/ChupCore\.framework/)' || true)
[[ -z "$BAD" ]] || fail "Liên kết tới thư viện ngoài hệ thống: $BAD"

# Không được có mã mạng trong binary
nm -u "$BIN" 2>/dev/null | grep -qiE 'URLSession|nw_connection|NWConnection' && fail "Phát hiện API mạng trong binary"

echo "✔ verify-security: đạt"
```

`scripts/test-verify-security.sh`: kiểm thử âm tính. Script này sao chép `build/Chụp.app` vào thư mục tạm, ký lại bằng một file entitlements có thêm `com.apple.security.network.client`, chạy `verify-security.sh` và **yêu cầu nó thất bại**. Nếu verify lại báo đạt thì script in `✘` và trả mã lỗi 1.

**Kiểm chứng:**
- [ ] `./scripts/build-app.sh` in `✔ verify-security: đạt`
- [ ] `./scripts/test-verify-security.sh` in rằng verify đã chặn quyền mạng
- [ ] `codesign -dv build/Chụp.app` cho thấy `TeamIdentifier=438RLR53H4`
- [ ] Thêm `build/` vào `.gitignore` (đã có)

**Commit:** `chore: script build có ký và kiểm tra bảo mật`

---

## Nhiệm vụ 3 — `Geometry` (TDD)

`ChupCoreTests/GeometryTests.swift`: viết trước.
```swift
import XCTest
@testable import ChupCore

final class GeometryTests: XCTestCase {
    func testRectFromDragIsNormalizedWhenDraggingBackwards() {
        let r = Geometry.rect(from: CGPoint(x: 100, y: 80), to: CGPoint(x: 40, y: 20))
        XCTAssertEqual(r, CGRect(x: 40, y: 20, width: 60, height: 60))
    }

    func testPixelRectFlipsYAndScalesOnRetina() {
        // Màn hình 1000x800 điểm, chọn vùng ở góc dưới-trái (Cocoa) → góc dưới-trái của ảnh (gốc trên-trái)
        let px = Geometry.pixelRect(forSelection: CGRect(x: 10, y: 20, width: 100, height: 50),
                                    screenSizeInPoints: CGSize(width: 1000, height: 800), scale: 2)
        XCTAssertEqual(px, CGRect(x: 20, y: 1460, width: 200, height: 100))
    }

    func testPixelRectAtScale1() {
        let px = Geometry.pixelRect(forSelection: CGRect(x: 0, y: 700, width: 50, height: 100),
                                    screenSizeInPoints: CGSize(width: 1000, height: 800), scale: 1)
        XCTAssertEqual(px, CGRect(x: 0, y: 0, width: 50, height: 100))
    }

    func testPixelRectIsClippedToScreen() {
        let px = Geometry.pixelRect(forSelection: CGRect(x: -20, y: 780, width: 60, height: 60),
                                    screenSizeInPoints: CGSize(width: 1000, height: 800), scale: 1)
        XCTAssertEqual(px, CGRect(x: 0, y: 0, width: 40, height: 20))
    }

    func testPixelRectOutsideScreenIsNull() {
        let px = Geometry.pixelRect(forSelection: CGRect(x: 2000, y: 0, width: 10, height: 10),
                                    screenSizeInPoints: CGSize(width: 1000, height: 800), scale: 2)
        XCTAssertTrue(px.isNull)
    }

    func testCGToCocoaOnPrimaryScreen() {
        let r = Geometry.cocoaRect(fromCG: CGRect(x: 100, y: 50, width: 300, height: 200), primaryScreenHeight: 900)
        XCTAssertEqual(r, CGRect(x: 100, y: 650, width: 300, height: 200))
    }

    func testCGToCocoaOnSecondaryScreenAbovePrimary() {
        // Màn hình phụ đặt phía trên màn hình chính: y của CG là số âm
        let r = Geometry.cocoaRect(fromCG: CGRect(x: 0, y: -1000, width: 400, height: 300), primaryScreenHeight: 900)
        XCTAssertEqual(r, CGRect(x: 0, y: 1600, width: 400, height: 300))
    }

    func testTinySelectionCountsAsClick() {
        XCTAssertTrue(Geometry.isClick(CGRect(x: 0, y: 0, width: 3, height: 100)))
        XCTAssertTrue(Geometry.isClick(CGRect(x: 0, y: 0, width: 100, height: 3.9)))
        XCTAssertFalse(Geometry.isClick(CGRect(x: 0, y: 0, width: 4, height: 4)))
    }
}
```
Chạy test để thấy đỏ (chưa có `Geometry`).

`ChupCore/Geometry.swift`
```swift
import CoreGraphics

/// Các phép tính toạ độ thuần, không phụ thuộc AppKit.
public enum Geometry {
    /// Hình chữ nhật chuẩn hoá từ hai điểm kéo chuột (kéo theo chiều nào cũng được).
    public static func rect(from a: CGPoint, to b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// Đổi vùng chọn (điểm, gốc dưới-trái, trong khung của một màn hình) sang vùng pixel
    /// (gốc trên-trái) trên ảnh chụp màn hình đó. Trả `.null` nếu vùng nằm ngoài màn hình.
    public static func pixelRect(forSelection selection: CGRect, screenSizeInPoints size: CGSize, scale: CGFloat) -> CGRect {
        let clipped = selection.intersection(CGRect(origin: .zero, size: size))
        guard !clipped.isNull, !clipped.isEmpty else { return .null }
        return CGRect(x: clipped.minX * scale,
                      y: (size.height - clipped.maxY) * scale,
                      width: clipped.width * scale,
                      height: clipped.height * scale).integral
    }

    /// Đổi khung toàn cục kiểu CoreGraphics (gốc trên-trái màn hình chính, như `SCWindow.frame`)
    /// sang kiểu Cocoa (gốc dưới-trái màn hình chính, như `NSWindow.frame`).
    public static func cocoaRect(fromCG rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Vùng quá nhỏ (một chiều dưới ngưỡng) được coi là cú bấm chuột, không phải vùng chọn.
    public static func isClick(_ rect: CGRect, threshold: CGFloat = 4) -> Bool {
        rect.width < threshold || rect.height < threshold
    }
}
```

**Kiểm chứng:** [ ] chạy test, 8 test của Geometry đều xanh.
**Commit:** `feat(core): Geometry – quy đổi toạ độ điểm/pixel và CG/Cocoa`

---

## Nhiệm vụ 4 — `FileNamer` (TDD)

`ChupCoreTests/FileNamerTests.swift`
```swift
import XCTest
@testable import ChupCore

final class FileNamerTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return c
    }()

    func testBaseNameFormat() {
        let date = calendar.date(from: DateComponents(year: 2026, month: 10, day: 28, hour: 23, minute: 41, second: 5))!
        XCTAssertEqual(FileNamer.baseName(for: date, calendar: calendar), "Chụp 2026-10-28 lúc 23.41.05")
    }

    func testUniqueURLWithoutConflict() {
        let dir = URL(fileURLWithPath: "/tmp/x")
        let url = FileNamer.uniqueURL(in: dir, base: "A", ext: "png", exists: { _ in false })
        XCTAssertEqual(url.lastPathComponent, "A.png")
    }

    func testUniqueURLAddsSuffixOnConflict() {
        let dir = URL(fileURLWithPath: "/tmp/x")
        let taken: Set<String> = ["A.png", "A (2).png"]
        let url = FileNamer.uniqueURL(in: dir, base: "A", ext: "png", exists: { taken.contains($0.lastPathComponent) })
        XCTAssertEqual(url.lastPathComponent, "A (3).png")
    }
}
```

`ChupCore/FileNamer.swift`
```swift
import Foundation

/// Đặt tên file ảnh chụp và tránh trùng tên.
public enum FileNamer {
    public static func baseName(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "Chụp %04d-%02d-%02d lúc %02d.%02d.%02d",
                      c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    /// `exists` được truyền vào để kiểm thử không cần chạm ổ đĩa.
    public static func uniqueURL(in directory: URL, base: String, ext: String,
                                 exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL {
        var url = directory.appendingPathComponent("\(base).\(ext)")
        var n = 2
        while exists(url) {
            url = directory.appendingPathComponent("\(base) (\(n)).\(ext)")
            n += 1
        }
        return url
    }
}
```

**Kiểm chứng:** [ ] 3 test xanh. **Commit:** `feat(core): FileNamer – tên file và hậu tố khi trùng`

---

## Nhiệm vụ 5 — `ImageEncoder` (TDD)

Kiểm thử (`ChupCoreTests/ImageEncoderTests.swift`):
- Tạo một `CGImage` 6×4 bằng `CGContext` (RGBA, tô đỏ).
- `testPNGRoundTrip`: mã hoá PNG, đọc lại bằng `CGImageSourceCreateWithData` → kiểu `public.png`, rộng 6, cao 4.
- `testJPGRoundTrip`: kiểu `public.jpeg`.
- `testNoLocationOrDeviceMetadata`: thuộc tính đọc lại **không có** `kCGImagePropertyGPSDictionary`, `kCGImagePropertyTIFFDictionary[Make/Model]` và `kCGImagePropertyExifDictionary`.
- `testThumbnailMaxWidth`: ảnh 1000×500 → thumbnail rộng 320, cao 160.
- `testThumbnailDoesNotUpscale`: ảnh 100×50 → thumbnail vẫn 100×50.

`ChupCore/ImageEncoder.swift`
```swift
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum ImageFormat: String, CaseIterable, Sendable {
    case png, jpg
    public var fileExtension: String { rawValue }
    public var utType: UTType { self == .png ? .png : .jpeg }
}

public enum ImageEncoderError: Error { case cannotCreateDestination, finalizeFailed, cannotCreateThumbnail }

/// Mã hoá ảnh bằng ImageIO, không ghi metadata vị trí/thiết bị.
public enum ImageEncoder {
    public static func data(from image: CGImage, format: ImageFormat) throws -> Data {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, format.utType.identifier as CFString, 1, nil) else {
            throw ImageEncoderError.cannotCreateDestination
        }
        var props: [CFString: Any] = [:]
        if format == .jpg { props[kCGImageDestinationLossyCompressionQuality] = 0.9 }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ImageEncoderError.finalizeFailed }
        return out as Data
    }

    /// Ảnh thu nhỏ theo chiều rộng tối đa, giữ tỉ lệ, không phóng to ảnh nhỏ.
    public static func thumbnail(from image: CGImage, maxWidth: Int = 320) throws -> CGImage {
        guard image.width > maxWidth else { return image }
        let png = try data(from: image, format: .png)
        let maxSide = max(maxWidth, Int((Double(maxWidth) * Double(image.height) / Double(image.width)).rounded()))
        guard let src = CGImageSourceCreateWithData(png as CFData, nil),
              let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxSide,
                kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { throw ImageEncoderError.cannotCreateThumbnail }
        return thumb
    }
}
```
Ghi chú: `kCGImageSourceThumbnailMaxPixelSize` giới hạn **cạnh dài**. Với ảnh dọc (cao hơn rộng), cạnh dài là chiều cao, nên phải tính lại như trong mã để chiều rộng ra đúng 320. Thêm test `testThumbnailPortrait`: ảnh 500×1000 → rộng 320, cao 640.

**Kiểm chứng:** [ ] 6 test xanh. **Commit:** `feat(core): ImageEncoder – PNG/JPG không metadata, ảnh thu nhỏ`

---

## Nhiệm vụ 6 — `Preferences` (TDD)

Kiểm thử dùng `UserDefaults(suiteName: "ChupTests.\(UUID())")`, xoá domain trong `tearDown`:
- `testDefaults`: format `.png`, autoSave `true`, copyToClipboard `true`, windowShadow `true`, playSound `true`, retention `.days30`, saveFolderBookmark `nil`, hasCompletedOnboarding `false`.
- `testRoundTrip`: gán từng giá trị rồi tạo `Preferences` mới trên cùng suite và đọc lại đúng.
- `testUnknownFormatFallsBackToPNG`: ghi chuỗi `"webp"` vào khoá format → đọc ra `.png`.
- `testRetentionIntervals`: `.days7.interval == 7*86400`, `.forever.interval == nil`.

`ChupCore/Preferences.swift`
```swift
import Foundation

public enum RetentionPolicy: Int, CaseIterable, Sendable {
    case days7 = 7, days30 = 30, days90 = 90, forever = 0
    public var interval: TimeInterval? { self == .forever ? nil : TimeInterval(rawValue) * 86_400 }
}

/// Bọc UserDefaults có kiểu rõ ràng. Mọi giá trị mặc định nằm ở một chỗ.
public final class Preferences: @unchecked Sendable {
    private enum Key {
        static let format = "format", autoSave = "autoSave", copyToClipboard = "copyToClipboard"
        static let windowShadow = "windowShadow", playSound = "playSound", retention = "retentionDays"
        static let saveFolderBookmark = "saveFolderBookmark", onboarding = "hasCompletedOnboarding"
    }
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.format: ImageFormat.png.rawValue, Key.autoSave: true, Key.copyToClipboard: true,
            Key.windowShadow: true, Key.playSound: true, Key.retention: RetentionPolicy.days30.rawValue,
            Key.onboarding: false,
        ])
    }

    public var format: ImageFormat {
        get { ImageFormat(rawValue: defaults.string(forKey: Key.format) ?? "") ?? .png }
        set { defaults.set(newValue.rawValue, forKey: Key.format) }
    }
    public var autoSave: Bool { get { defaults.bool(forKey: Key.autoSave) } set { defaults.set(newValue, forKey: Key.autoSave) } }
    public var copyToClipboard: Bool { get { defaults.bool(forKey: Key.copyToClipboard) } set { defaults.set(newValue, forKey: Key.copyToClipboard) } }
    public var windowShadow: Bool { get { defaults.bool(forKey: Key.windowShadow) } set { defaults.set(newValue, forKey: Key.windowShadow) } }
    public var playSound: Bool { get { defaults.bool(forKey: Key.playSound) } set { defaults.set(newValue, forKey: Key.playSound) } }
    public var retention: RetentionPolicy {
        get { RetentionPolicy(rawValue: defaults.integer(forKey: Key.retention)) ?? .days30 }
        set { defaults.set(newValue.rawValue, forKey: Key.retention) }
    }
    public var saveFolderBookmark: Data? { get { defaults.data(forKey: Key.saveFolderBookmark) } set { defaults.set(newValue, forKey: Key.saveFolderBookmark) } }
    public var hasCompletedOnboarding: Bool { get { defaults.bool(forKey: Key.onboarding) } set { defaults.set(newValue, forKey: Key.onboarding) } }
}
```

**Kiểm chứng:** [ ] 4 test xanh. **Commit:** `feat(core): Preferences – cấu hình có kiểu và giá trị mặc định`

---

## Nhiệm vụ 7 — `HistoryStore` (TDD)

**Giao diện:**
```swift
public struct HistoryItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let pixelWidth: Int
    public let pixelHeight: Int
    public var exportedPath: String?
}

public actor HistoryStore {
    public init(directory: URL, now: @escaping @Sendable () -> Date = { Date() }) throws
    public var items: [HistoryItem] { get }                 // mới nhất trước
    public func add(image: CGImage, exportedURL: URL?) throws -> HistoryItem
    public func imageURL(for id: UUID) -> URL               // <dir>/<id>.png
    public func thumbnailURL(for id: UUID) -> URL           // <dir>/<id>-thumb.png
    public func setExportedURL(_ url: URL?, for id: UUID) throws
    public func remove(_ id: UUID) throws
    public func removeAll() throws
    @discardableResult public func purge(policy: RetentionPolicy) throws -> Int
}
```

**Kiểm thử** (`ChupCoreTests/HistoryStoreTests.swift`), mỗi test dùng một thư mục tạm riêng và đồng hồ giả (`final class Clock: @unchecked Sendable { var now: Date }`):
1. `testAddWritesImageThumbnailAndIndex`: sau `add`, tồn tại `<id>.png`, `<id>-thumb.png` và `index.json`; `items.count == 1`; kích thước pixel đúng.
2. `testItemsNewestFirst`: thêm hai mục cách nhau 10 giây → mục sau đứng đầu.
3. `testReloadFromDisk`: tạo store mới trên cùng thư mục → `items` giống hệt.
4. `testRemoveDeletesFiles`: `remove` xoá cả hai file và mục trong chỉ mục.
5. `testRemoveAll`.
6. `testPurgeRemovesOnlyExpired`: thêm mục ở ngày 0 và ngày 25, đặt đồng hồ sang ngày 31, `purge(.days30)` → trả 1, còn lại mục ngày 25.
7. `testPurgeForeverKeepsAll`.
8. `testCorruptIndexIsQuarantinedAndRebuilt`: ghi `"{hỏng"` vào `index.json` rồi tạo store mới → có file `index.corrupt-*.json`, `items` được dựng lại từ các file `*.png` còn lại (bỏ qua `*-thumb.png`), với kích thước đọc bằng `CGImageSource` và `createdAt` lấy từ ngày tạo file.
9. `testSetExportedURL`.

**Triển khai:**
- Ghi `index.json` bằng `JSONEncoder` (`dateEncodingStrategy = .iso8601`), ghi nguyên tử (`.atomic`).
- `add`: mã hoá PNG và thumbnail bằng `ImageEncoder`, ghi file, chèn vào đầu mảng, lưu chỉ mục.
- Dựng lại chỉ mục khi hỏng: đổi tên file hỏng thành `index.corrupt-<yyyyMMdd-HHmmss>.json` theo đồng hồ `now`, liệt kê `*.png`, bỏ `*-thumb.png`, lấy UUID từ tên file (tên không phải UUID thì bỏ qua), sắp xếp mới nhất trước, lưu chỉ mục mới.

**Kiểm chứng:** [ ] 9 test xanh. **Commit:** `feat(core): HistoryStore – lịch sử ảnh chụp, dọn quá hạn, tự phục hồi chỉ mục`

---

## Nhiệm vụ 8 — `KeyCombo` và `HotkeyService`

`ChupCore/KeyCombo.swift`: giá trị cố định, không import Carbon để framework thuần.
```swift
/// Tổ hợp phím theo mã Carbon. cmdKey = 0x0100, shiftKey = 0x0200.
public struct KeyCombo: Hashable, Sendable {
    public let keyCode: UInt32
    public let modifiers: UInt32
    public static let cmdShift: UInt32 = 0x0100 | 0x0200
    public static let fullScreen = KeyCombo(keyCode: 0x14, modifiers: cmdShift) // ⌘⇧3 (kVK_ANSI_3)
    public static let region     = KeyCombo(keyCode: 0x15, modifiers: cmdShift) // ⌘⇧4 (kVK_ANSI_4)
    public static let toolbar    = KeyCombo(keyCode: 0x17, modifiers: cmdShift) // ⌘⇧5 (kVK_ANSI_5)
}
```
Test `KeyComboTests`: so 3 hằng số với `kVK_ANSI_3/4/5` và `cmdKey | shiftKey`. Test target được phép `import Carbon` để đối chiếu, nhờ vậy nếu gõ nhầm mã phím thì test sẽ bắt được.

`Chup/Hotkeys/HotkeyService.swift`
```swift
import Carbon
import ChupCore

/// Phím tắt toàn cục qua Carbon. Không cần quyền Trợ năng; chỉ nhận đúng các tổ hợp đã đăng ký.
@MainActor
final class HotkeyService {
    enum Action: UInt32, CaseIterable { case fullScreen = 1, region = 2, toolbar = 3 }

    var onAction: ((Action) -> Void)?
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x4348_5550 // 'CHUP'

    /// Trả về các phím đăng ký thất bại (thường do app khác đã giữ).
    @discardableResult
    func start() -> [Action] {
        stop()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard let userData, let action = HotkeyService.Action(rawValue: hotKeyID.id) else { return noErr }
            let service = Unmanaged<HotkeyService>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { service.onAction?(action) }
            return noErr
        }, 1, &spec, me, &handler)

        var failed: [Action] = []
        for action in Action.allCases {
            let combo = Self.combo(for: action)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(combo.keyCode, combo.modifiers,
                                             EventHotKeyID(signature: Self.signature, id: action.rawValue),
                                             GetEventDispatcherTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) } else { failed.append(action) }
        }
        return failed
    }

    func stop() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private static func combo(for action: Action) -> KeyCombo {
        switch action {
        case .fullScreen: .fullScreen
        case .region: .region
        case .toolbar: .toolbar
        }
    }
}
```
Lưu ý: khi phím chụp của macOS còn bật, `RegisterEventHotKey` vẫn trả `noErr` nhưng sự kiện không bao giờ tới app. Vì thế Onboarding (Nhiệm vụ 17) cần bước "Bấm ⌘⇧4 để thử".

**Kiểm chứng:**
- [ ] Test `KeyComboTests` xanh
- [ ] Gắn tạm `onAction` in ra console trong `AppDelegate`. Tắt phím chụp của macOS trong Keyboard Shortcuts, chạy app, bấm ⌘⇧3/4/5 → console in đúng 3 hành động. Gỡ đoạn in tạm trước khi commit.

**Commit:** `feat(hotkeys): phím tắt ⌘⇧3/4/5 bằng Carbon, không cần quyền Trợ năng`

---

## Nhiệm vụ 9 — `CaptureEngine` và `WindowCatalog`

`Chup/Capture/DisplaySnapshot.swift`
```swift
import CoreGraphics

/// Ảnh "đóng băng" của một màn hình tại thời điểm bấm phím.
struct DisplaySnapshot {
    let displayID: CGDirectDisplayID
    let image: CGImage          // pixel thật
    let frame: CGRect           // khung Cocoa của NSScreen, theo điểm
    let scale: CGFloat          // backingScaleFactor
}
```

`Chup/Capture/CaptureEngine.swift`: các hàm chính:
```swift
import AppKit
import ScreenCaptureKit

enum CaptureError: Error { case noPermission, displayNotFound, windowNotFound }

@MainActor
final class CaptureEngine {
    /// Chụp mọi màn hình, loại cửa sổ của chính app, không kèm con trỏ.
    func snapshotAllDisplays() async throws -> [DisplaySnapshot] {
        guard CGPreflightScreenCaptureAccess() else { throw CaptureError.noPermission }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let ownWindows = content.windows.filter { $0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier }
        var result: [DisplaySnapshot] = []
        for screen in NSScreen.screens {
            guard let id = screen.displayID,
                  let display = content.displays.first(where: { $0.displayID == id }) else { continue }
            let image = try await capture(display: display, scale: screen.backingScaleFactor, excluding: ownWindows)
            result.append(DisplaySnapshot(displayID: id, image: image, frame: screen.frame, scale: screen.backingScaleFactor))
        }
        return result
    }

    func captureDisplay(containing point: NSPoint) async throws -> CGImage { /* tìm NSScreen chứa điểm → capture(display:) */ }

    func captureWindow(_ window: SCWindow, shadow: Bool) async throws -> CGImage {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        config.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        config.showsCursor = false
        config.captureResolution = .best
        config.ignoreShadowsSingleWindow = !shadow
        config.shouldBeOpaque = false
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    private func capture(display: SCDisplay, scale: CGFloat, excluding: [SCWindow]) async throws -> CGImage {
        let filter = SCContentFilter(display: display, excludingWindows: excluding)
        let config = SCStreamConfiguration()
        config.width = Int(CGFloat(display.width) * scale)
        config.height = Int(CGFloat(display.height) * scale)
        config.showsCursor = false
        config.captureResolution = .best
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
```

`Chup/Capture/WindowCatalog.swift`: `func windows() async throws -> [(window: SCWindow, cocoaFrame: CGRect)]`, chỉ giữ cửa sổ có `isOnScreen`, `windowLayer == 0`, không thuộc bundle của Chụp, khung không rỗng. Danh sách xếp theo thứ tự trên-xuống-dưới mà `SCShareableContent` trả về. Khung được đổi sang kiểu Cocoa bằng `Geometry.cocoaRect(fromCG:primaryScreenHeight:)`, trong đó `primaryScreenHeight = NSScreen.screens[0].frame.height`.

**Rủi ro cần kiểm chứng:**
- Với cửa sổ có bóng đổ, `filter.contentRect` có thể **không** gồm phần bóng, khiến bóng bị cắt. Nếu bị cắt, nới kích thước theo `NSWindow.shadow` mặc định (khoảng 30 điểm mỗi cạnh) hoặc dùng `config.width/height = 0` để ScreenCaptureKit tự chọn kích thước. Ghi lại cách đã chọn vào README.
- Ảnh cửa sổ phải có nền trong suốt. Kiểm tra bằng cách mở file PNG trong Preview trên nền ca-rô.

**Kiểm chứng (tạm):** thêm mục menu ẩn "Thử: chụp màn hình vào clipboard". Lần đầu bấm, macOS hỏi quyền Ghi màn hình; cấp quyền rồi bấm lại → dán vào Preview (⌘N) thấy ảnh đúng độ phân giải Retina. Gỡ mục thử trước khi commit, hoặc để lại sau `#if DEBUG`.

**Commit:** `feat(capture): CaptureEngine và WindowCatalog trên ScreenCaptureKit`

---

## Nhiệm vụ 10 — `FolderAccess` và `OutputService`

`Chup/Output/FolderAccess.swift` (`@MainActor`):
- `defaultFolder`: `FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("Screenshots")`. Trong sandbox, thư mục `Pictures` trong container là liên kết tới `~/Pictures` thật nhờ entitlement `assets.pictures`. Tạo thư mục nếu chưa có.
- `currentFolder() -> URL`: nếu có `prefs.saveFolderBookmark` thì phân giải với `.withSecurityScope`. Khi bookmark `isStale`, tạo lại bookmark. Khi phân giải lỗi hoặc thư mục không còn, xoá bookmark, quay về `defaultFolder` và ghi cờ `didFallBack = true` để giao diện báo cho người dùng.
- `chooseFolder()`: mở `NSOpenPanel` (chỉ chọn thư mục, cho tạo thư mục mới), lưu bookmark `.withSecurityScope`.
- `withAccess<T>(_ body: (URL) throws -> T) rethrows -> T`: gọi `startAccessingSecurityScopedResource` / `stop…` bao quanh thao tác ghi.

`Chup/Output/OutputService.swift` (`@MainActor`):
```swift
struct OutputResult { let fileURL: URL?; let error: Error? }

func deliver(_ image: CGImage) async -> OutputResult
```
1. Nếu `prefs.copyToClipboard`: `NSPasteboard.general.clearContents()`, ghi dữ liệu `.png` (từ `ImageEncoder`) và `.tiff` (từ `NSImage(cgImage:size:).tiffRepresentation`).
2. Nếu `prefs.autoSave`: mã hoá theo `prefs.format`, sau đó trong `Task.detached` ghi file với `Data.write(to:options: .atomic)` vào `FileNamer.uniqueURL(...)` bên trong `withAccess`. Lỗi được trả trong `OutputResult.error`, không ném ra ngoài.
3. Phát âm thanh nếu `prefs.playSound`: `NSSound(contentsOfFile: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif", byReference: true)?.play()`. File không tồn tại thì bỏ qua, không lỗi.

**Kiểm chứng:**
- [ ] Nối tạm vào mục menu thử của Nhiệm vụ 9: chụp xong file xuất hiện trong `~/Pictures/Screenshots` với tên đúng định dạng, và clipboard dán được.
- [ ] Đổi thư mục lưu sang một thư mục trên Desktop, thoát app, mở lại, chụp: file vào đúng thư mục mới (bookmark hoạt động).
- [ ] Xoá thư mục đã chọn rồi chụp: file vào `~/Pictures/Screenshots` và `didFallBack == true`.
- [ ] `mdls` file vừa lưu: không có `kMDItemLatitude`, `kMDItemAcquisitionMake`.

**Commit:** `feat(output): clipboard, lưu file qua bookmark sandbox, âm thanh chụp`

---

## Nhiệm vụ 11 — Lớp phủ chọn vùng và chọn cửa sổ

**Files:** `Chup/Selection/SelectionOverlayWindow.swift`, `SelectionView.swift`, `Magnifier.swift`, `SelectionController.swift`.

`SelectionController` (`@MainActor`) điều khiển một lượt chọn:
```swift
enum SelectionResult {
    case region(snapshot: DisplaySnapshot, pixelRect: CGRect)
    case window(SCWindow)
    case cancelled
}
func run(snapshots: [DisplaySnapshot], windows: [(SCWindow, CGRect)], startInWindowMode: Bool) async -> SelectionResult
```
- Mỗi `DisplaySnapshot` có một `SelectionOverlayWindow`: `NSWindow` kiểu `.borderless`, `frame = snapshot.frame`, `level = .screenSaver`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`, `isOpaque = true`, `hasShadow = false`. Override `canBecomeKey` trả `true` để nhận phím Esc và Space.
- `NSApp.activate()` trước khi `makeKeyAndOrderFront`, vì app là `LSUIElement` và cần focus. Đặt `NSCursor.crosshair`.
- `SelectionView` vẽ ảnh đóng băng, phủ lớp đen 35%, rồi khoét vùng chọn (vẽ lại ảnh gốc trong vùng chọn) và viền trắng 1 điểm. Nhãn kích thước tính theo pixel `w × h`. Kính lúp (`Magnifier`) phóng 8 lần quanh con trỏ, kèm toạ độ pixel.
- Kéo chuột chỉ trong màn hình nơi bắt đầu; các lớp phủ khác bỏ qua sự kiện chuột cho tới khi lượt chọn kết thúc.
- `mouseUp`: `rect = Geometry.rect(from:to:)`. Nếu `Geometry.isClick(rect)` thì bỏ qua. Nếu không, `pixelRect = Geometry.pixelRect(forSelection:screenSizeInPoints:scale:)` → trả `.region`.
- **Space** chuyển qua lại chế độ cửa sổ: ẩn vùng chọn, tô sáng cửa sổ đầu tiên trong `windows` có `cocoaFrame` chứa con trỏ (khung đổi về toạ độ cục bộ của overlay bằng `rect.offsetBy(dx: -screen.minX, dy: -screen.minY)`). Bấm chuột → trả `.window`.
- **Esc** hoặc **chuột phải** → `.cancelled`.
- Lắng nghe `NSApplication.didChangeScreenParametersNotification` → `.cancelled`.
- Kết thúc lượt: đóng mọi overlay, `NSCursor.arrow.set()`.

Cắt ảnh vùng chọn: `snapshot.image.cropping(to: pixelRect)` (thực hiện trong `CaptureCoordinator`).

**Kiểm chứng (thủ công, sau khi nối ở Nhiệm vụ 12):**
- [ ] Ảnh vùng chọn khớp chính xác với vùng đã kéo (so sánh bằng mắt ở 200% trong Preview)
- [ ] Nhãn kích thước khớp với kích thước pixel của file
- [ ] Kéo ngược chiều vẫn đúng
- [ ] Space → tô sáng cửa sổ dưới con trỏ → bấm chụp đúng cửa sổ
- [ ] Esc và chuột phải đều huỷ; con trỏ trở lại bình thường

**Commit:** `feat(selection): lớp phủ chọn vùng đóng băng, kính lúp, chọn cửa sổ`

---

## Nhiệm vụ 12 — `CaptureCoordinator` và nối các phím tắt

`Chup/App/CaptureCoordinator.swift` (`@MainActor`):
```swift
enum CaptureMode { case region, window, fullScreen }

func start(_ mode: CaptureMode, delay: Duration = .zero) async
```
- Cờ `isCapturing`: khi đang có một lượt chụp thì bỏ qua lần gọi mới (spec 6).
- Chưa có quyền (`CGPreflightScreenCaptureAccess() == false`) → mở Onboarding ở bước 1 rồi dừng.
- `delay > 0` → `try await Task.sleep(for: delay)` (thanh ⌘⇧5 có hiện đếm ngược).
- `.fullScreen`: `captureDisplay(containing: NSEvent.mouseLocation)` → `finish(image)`.
- `.region` / `.window`: `snapshotAllDisplays()` và `WindowCatalog.windows()` → `SelectionController.run(...)` → cắt ảnh vùng chọn, hoặc `captureWindow(_, shadow: prefs.windowShadow)` → `finish(image)`.
- `finish(image)`: `OutputService.deliver` → `HistoryStore.add(image:exportedURL:)` → `QuickOverlay.show(item:image:result:)` (Nhiệm vụ 13; trước khi có thì bỏ qua bước này).
- Mọi lỗi ScreenCaptureKit đều được bắt, đóng lớp phủ và hiện một thông báo ngắn (`NSAlert` dạng sheet-less, hoặc dòng trạng thái ở menu). App không bị sập.

`AppDelegate`: tạo `Preferences`, `HistoryStore` (thư mục `Application Support/History` trong container), `CaptureEngine`, `OutputService`, `CaptureCoordinator`, `HotkeyService` (`onAction` → coordinator). Gọi `purge` lúc khởi động và đặt `Timer` mỗi 24 giờ.

`MenuBarController`: các mục "Chụp vùng ⌘⇧4", "Chụp cửa sổ", "Chụp toàn màn hình ⌘⇧3", "Thanh công cụ ⌘⇧5", phân cách, "Lịch sử…", "Cài đặt…", "Hướng dẫn…", phân cách, "Thoát Chụp". Phím tắt chỉ hiển thị làm nhãn, không đăng ký lại bằng `keyEquivalent`. Nếu `HotkeyService.start()` báo thất bại thì thêm dòng "⚠️ Phím tắt chưa hoạt động" mở Hướng dẫn bước 2.

**Kiểm chứng:**
- [ ] ⌘⇧3 → file và clipboard có ảnh màn hình chứa con trỏ
- [ ] ⌘⇧4 → chọn vùng → file và clipboard
- [ ] Bấm ⌘⇧4 hai lần liên tiếp nhanh: chỉ một lượt chạy
- [ ] Các mục menu chụp hoạt động y như phím tắt

**Commit:** `feat(app): CaptureCoordinator, nối phím tắt và menu`

---

## Nhiệm vụ 13 — Overlay ảnh thu nhỏ

**Files:** `Chup/QuickOverlay/QuickOverlayController.swift`, `QuickOverlayPanel.swift`, `ThumbnailCardView.swift` (SwiftUI trong `NSHostingView`), `DragSourceView.swift` (AppKit).

- `QuickOverlayPanel`: `NSPanel` với `styleMask [.nonactivatingPanel, .borderless]`, `level = .floating`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`, `hidesOnDeactivate = false`, nền trong suốt.
- Vị trí: góc dưới-trái `visibleFrame` của màn hình chứa con trỏ, lề 16 điểm. Tối đa 5 thẻ, thẻ mới nhất nằm dưới cùng, thẻ cũ nhất bị đẩy ra khi vượt quá 5.
- Mỗi thẻ: ảnh thu nhỏ; khi rê chuột hiện các nút **Copy**, **Lưu thành…** (`NSSavePanel`), **Hiện trong Finder** (`NSWorkspace.shared.activateFileViewerSelecting([url.resolvingSymlinksInPath()])`), **Xoá** (xoá file đã xuất và mục lịch sử), **Đóng**. Nếu `OutputResult.error != nil` thì thẻ có dải đỏ "Không lưu được file" và nút "Chọn thư mục khác" (`FolderAccess.chooseFolder()`).
- Kéo-thả: `DragSourceView` là `NSView` theo `NSDraggingSource`. Khi bắt đầu kéo, tạo `NSDraggingItem` với `fileURL` đã lưu; nếu chưa có file thì dùng `NSPasteboardItem` chứa dữ liệu PNG. Hỗ trợ `.copy` ra ngoài app.
- Tự ẩn sau 6 giây (`Task.sleep`). `NSTrackingArea` dừng đếm khi chuột vào thẻ và đếm lại từ đầu khi chuột ra.

**Kiểm chứng:**
- [ ] Chụp 6 lần liên tiếp: chỉ còn 5 thẻ, ảnh mới nhất ở dưới cùng
- [ ] Kéo thẻ vào Finder (tạo file), Zalo (gửi ảnh), Xcode (thêm vào asset)
- [ ] Rê chuột giữ thẻ không tự ẩn; rời chuột 6 giây thì thẻ ẩn
- [ ] Xoá trong thẻ: file trong thư mục lưu biến mất, Lịch sử cũng mất mục đó
- [ ] Đổi thư mục lưu sang thư mục chỉ đọc → thẻ báo lỗi, ảnh vẫn dán được từ clipboard

**Commit:** `feat(overlay): ảnh thu nhỏ ở góc màn hình, thao tác nhanh, kéo-thả`

---

## Nhiệm vụ 14 — Cửa sổ Lịch sử

**Files:** `Chup/History/HistoryWindowController.swift`, `HistoryView.swift`, `HistoryViewModel.swift` (`@MainActor @Observable`).

- `HistoryViewModel` đọc `await store.items` và nạp ảnh thu nhỏ bằng `NSImage(contentsOf: thumbnailURL)`.
- `HistoryView`: `LazyVGrid` (cột thích ứng, tối thiểu 160 điểm), mỗi ô hiện ảnh thu nhỏ, thời gian (định dạng tương đối) và kích thước pixel. Bấm đúp để copy lại ảnh gốc vào clipboard. Menu chuột phải gồm Copy, Lưu thành…, Hiện trong Finder (chỉ bật khi có `exportedPath`), Xoá.
- Thanh công cụ có nút "Xoá toàn bộ lịch sử", hỏi xác nhận trước khi xoá. Trạng thái rỗng hiện "Chưa có ảnh chụp nào".
- Cửa sổ mở từ menu "Lịch sử…". Khi mở, gọi `NSApp.activate()`.

**Kiểm chứng:**
- [ ] Lịch sử hiện đúng các ảnh vừa chụp, ảnh mới nhất đầu tiên
- [ ] Bấm đúp copy được ảnh gốc
- [ ] Xoá một mục và Xoá toàn bộ hoạt động, file trong `History/` bị xoá theo

**Commit:** `feat(history): cửa sổ lịch sử ảnh chụp`

---

## Nhiệm vụ 15 — Thanh công cụ ⌘⇧5 và hẹn giờ

**Files:** `Chup/Toolbar/CaptureToolbarController.swift`, `CaptureToolbarView.swift`.

- `NSPanel` nổi, căn giữa phía dưới màn hình chứa con trỏ. Gồm 3 nút chế độ (Vùng / Cửa sổ / Toàn màn hình), một menu hẹn giờ (Tắt / 3 giây / 10 giây; nhớ lựa chọn cuối trong `UserDefaults`), nút **Chụp** và nút Đóng. Esc đóng thanh.
- Bấm Chụp: đóng thanh → `coordinator.start(mode, delay:)`. Khi có hẹn giờ, hiện số đếm ngược lớn ở giữa màn hình (panel riêng, `ignoresMouseEvents = true`) và loại panel này khỏi ảnh chụp (nó là cửa sổ của Chụp nên `snapshotAllDisplays` đã loại sẵn).
- Để chỗ cho nút **Quay** của Giai đoạn 4 (chưa hiển thị).

**Kiểm chứng:**
- [ ] ⌘⇧5 mở thanh; 3 chế độ đều chụp đúng
- [ ] Hẹn giờ 3 giây và 10 giây đếm đúng, số đếm ngược không lọt vào ảnh
- [ ] Mở lại thanh vẫn giữ lựa chọn hẹn giờ lần trước

**Commit:** `feat(toolbar): thanh công cụ ⌘⇧5 và hẹn giờ chụp`

---

## Nhiệm vụ 16 — Cài đặt

**Files:** `Chup/Settings/SettingsView.swift`, `SettingsModel.swift` (`@MainActor @Observable`, bọc `Preferences`).

Thay `Settings { EmptyView() }` bằng `Settings { SettingsView(model:) }`. Giao diện dùng `Form` với `.formStyle(.grouped)` và các mục ở bảng 4.8 của spec:
- Thư mục lưu: hiện đường dẫn và nút "Đổi…" (`FolderAccess.chooseFolder()`), nút "Dùng mặc định"
- Định dạng: `Picker` PNG / JPG
- Bật/tắt: Tự lưu file, Copy vào clipboard, Bóng đổ khi chụp cửa sổ, Âm thanh chụp
- Giữ lịch sử: `Picker` 7 / 30 / 90 ngày / Mãi mãi. Đổi giá trị thì chạy `purge` ngay
- Mở cùng máy: `SMAppService.mainApp.register()` / `unregister()`. Trạng thái đọc từ `SMAppService.mainApp.status`

Menu "Cài đặt…" gọi `NSApp.activate()` rồi `SettingsLink`, hoặc `NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)` nếu gọi từ AppKit.

**Kiểm chứng:**
- [ ] Mỗi tuỳ chọn có tác dụng ngay ở lần chụp tiếp theo
- [ ] Bật "Mở cùng máy" → mục Chụp xuất hiện trong Login Items; tắt thì biến mất

**Commit:** `feat(settings): màn hình cài đặt`

---

## Nhiệm vụ 17 — Hướng dẫn lần đầu

**Files:** `Chup/Onboarding/OnboardingWindowController.swift`, `OnboardingView.swift`.

Ba bước, có nút Tiếp / Quay lại:
1. **Quyền Ghi màn hình.** Trạng thái lấy từ `CGPreflightScreenCaptureAccess()`, kiểm tra lại mỗi giây khi bước này đang mở. Có nút "Cấp quyền" (`CGRequestScreenCaptureAccess()`) và nút "Mở Cài đặt" (`x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture`). Ghi chú cho người dùng: macOS có thể yêu cầu mở lại app sau khi cấp quyền; có nút "Mở lại Chụp" (`NSWorkspace.shared.openApplication` chính app rồi `NSApp.terminate`).
2. **Tắt phím chụp của macOS.** Hướng dẫn từng bước kèm ảnh minh hoạ (System Settings → Keyboard → Keyboard Shortcuts… → Screenshots → bỏ chọn cả 5 mục), nút "Mở Cài đặt Bàn phím" (`x-apple.systempreferences:com.apple.Keyboard-Settings.extension`), và ô **"Bấm ⌘⇧4 để thử"**. Trong bước này, `HotkeyService.onAction` được chuyển hướng tạm thời: nhận được `.region` thì hiện ✅ và **không** chụp.
3. **Thư mục lưu.** Hiện thư mục mặc định, nút "Đổi…", nút "Xong" (đặt `hasCompletedOnboarding = true`).

Tự mở khi `!hasCompletedOnboarding`, hoặc khi coordinator phát hiện chưa có quyền. Menu "Hướng dẫn…" mở lại bất cứ lúc nào.

Kiểm tra hai đường dẫn `x-apple.systempreferences:` trên macOS 27. Đường dẫn nào không mở đúng trang thì thay bằng mở trang Privacy & Security / Keyboard chung, và ghi lại vào README.

**Kiểm chứng:**
- [ ] Gỡ quyền Ghi màn hình (`tccutil reset ScreenCapture com.nguyenvanhieu.Chup`), mở app → Onboarding hiện ở bước 1, cấp quyền → trạng thái chuyển xanh
- [ ] Bước 2: khi phím của macOS còn bật thì bấm ⌘⇧4 **không** hiện ✅; tắt phím của macOS rồi bấm lại thì hiện ✅
- [ ] Hoàn thành một lần, mở lại app thì Onboarding không tự hiện

**Commit:** `feat(onboarding): hướng dẫn cấp quyền và tắt phím chụp của macOS`

---

## Nhiệm vụ 18 — README, biểu tượng, kiểm thử nghiệm thu

1. **Biểu tượng app:** tạo `AppIcon` (có thể dùng skill `gemini-image` hoặc tự vẽ). Biểu tượng thanh menu giữ SF Symbol `camera.viewfinder`.
2. **`README.md`** tiếng Việt, theo cấu trúc README của DonMay: Chụp làm được gì, Yêu cầu, Build (`./scripts/build-app.sh`), Cài vào `/Applications`, Cấp quyền lần đầu, Phím tắt, Vị trí dữ liệu (thư mục lưu; lịch sử trong `~/Library/Containers/com.nguyenvanhieu.Chup/Data/Library/Application Support/History`), **Cam kết bảo mật** (tóm tắt mục 2 của spec và cách tự kiểm bằng `verify-security.sh`), Cấu trúc mã nguồn, Giới hạn đã biết, Lộ trình các giai đoạn tiếp theo.
3. **Cài bản dùng thật:** `./scripts/build-app.sh` rồi chép `build/Chụp.app` vào `/Applications`.
4. **Chạy toàn bộ danh sách kiểm tra thủ công ở mục 7 của spec**, đánh dấu kết quả ngay trong spec, kể cả các mục:
   - [ ] Build lại → cài đè → **không** bị hỏi lại quyền Ghi màn hình
   - [ ] Bật LuLu, dùng Chụp một ngày → LuLu **không** ghi nhận kết nối nào từ Chụp
5. Chạy lại toàn bộ test và `verify-security.sh` lần cuối.

**Commit:** `docs: README và nghiệm thu Giai đoạn 1`

---

## Thứ tự và phụ thuộc

```
1 Khung ─┬─ 2 Build/bảo mật
         ├─ 3 Geometry ─┐
         ├─ 4 FileNamer ┤
         ├─ 5 Encoder ──┼─ 7 History ─┐
         ├─ 6 Prefs ────┘             │
         └─ 8 Hotkeys                 │
9 Capture ─ 10 Output ─ 11 Selection ─ 12 Coordinator ─┬─ 13 Overlay
                                                       ├─ 14 History UI
                                                       ├─ 15 Toolbar
                                                       ├─ 16 Settings
                                                       └─ 17 Onboarding ─ 18 Nghiệm thu
```
Nhiệm vụ 3–6 và 8 độc lập với nhau. Nhiệm vụ 13–17 độc lập với nhau sau khi xong 12.

## Rủi ro đã biết

| Rủi ro | Cách xử lý |
|---|---|
| Bóng đổ của cửa sổ bị cắt khi chụp bằng `desktopIndependentWindow` | Kiểm ở Nhiệm vụ 9; nới khung hoặc để ScreenCaptureKit tự chọn kích thước |
| Đường dẫn `x-apple.systempreferences:` thay đổi trên macOS 27 | Kiểm ở Nhiệm vụ 17; dùng trang chung nếu cần |
| Chứng chỉ ký hết hạn ngày 2027-10-21 | Đổi `CHUP_SIGN_ID`; quyền Ghi màn hình sẽ phải cấp lại một lần |
| Sandbox chặn đọc file âm thanh hệ thống | Bỏ qua âm thanh một cách im lặng (Nhiệm vụ 10); nếu cần thì đưa file âm thanh tự làm vào app |
| Lớp phủ không nhận phím khi app khác đang ở chế độ toàn màn hình | `fullScreenAuxiliary` + `NSApp.activate()`; kiểm thủ công ở Nhiệm vụ 11 |
