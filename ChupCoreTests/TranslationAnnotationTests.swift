import ChupCore
import XCTest

final class TranslationAnnotationTests: XCTestCase {
    private func block() -> TranslationBlock {
        TranslationBlock(rect: CGRect(x: 10, y: 20, width: 300, height: 60), original: "Save the file",
                         translated: "Lưu tệp", background: RGBA(r: 0.1, g: 0.2, b: 0.6, a: 1))
    }

    func testRoundTrip() throws {
        let a = Annotation(kind: .translation(block()), style: AnnotationStyle())
        let back = try JSONDecoder().decode(Annotation.self, from: JSONEncoder().encode(a))
        XCTAssertEqual(back, a)
    }

    func testForegroundDefaultsToContrast() {
        XCTAssertEqual(block().foreground, .white)          // nền xanh đậm → chữ trắng
        var light = block()
        light = TranslationBlock(rect: light.rect, original: "", translated: "", background: .white)
        XCTAssertEqual(light.foreground, .black)
    }

    func testMissingForegroundDecodes() throws {
        let json = """
        {"type":"translation","id":"\(UUID().uuidString)","rect":[0,0,100,40],"original":"Hi","translated":"Chào",
         "background":[1,1,1,1]}
        """
        let a = try JSONDecoder().decode(Annotation.self, from: Data(json.utf8))
        guard case let .translation(b) = a.kind else { return XCTFail("sai loại") }
        XCTAssertEqual(b.translated, "Chào")
        XCTAssertEqual(b.foreground, .black)
    }

    func testDocumentShowTranslationDefaultsTrue() throws {
        var doc = AnnotationDocument(historyID: UUID(), canvasSize: CGSize(width: 100, height: 100))
        XCTAssertTrue(doc.showTranslation)
        var json = try JSONSerialization.jsonObject(with: doc.encoded()) as! [String: Any]
        json.removeValue(forKey: "showTranslation")
        let old = try AnnotationDocument.decode(JSONSerialization.data(withJSONObject: json))
        XCTAssertTrue(old.showTranslation)
        doc.showTranslation = false
        XCTAssertFalse(try AnnotationDocument.decode(doc.encoded()).showTranslation)
    }

    func testHitAndHandles() {
        let a = Annotation(kind: .translation(block()), style: AnnotationStyle())
        XCTAssertEqual(AnnotationGeometry.hitTest(CGPoint(x: 150, y: 50), in: [a]), a.id)
        XCTAssertNil(AnnotationGeometry.hitTest(CGPoint(x: 5, y: 5), in: [a]))
        XCTAssertEqual(AnnotationGeometry.bounds(of: a), block().rect)
        XCTAssertEqual(AnnotationGeometry.handles(of: a).count, 8)
        let r = AnnotationGeometry.resizing(a, handle: .bottomRight, to: CGPoint(x: 410, y: 100), constrain: false)
        guard case let .translation(b) = r.kind else { return XCTFail() }
        XCTAssertEqual(b.rect, CGRect(x: 10, y: 20, width: 400, height: 80))
        XCTAssertEqual(b.translated, "Lưu tệp")
        let m = AnnotationGeometry.moved(a, by: CGVector(dx: 5, dy: -5))
        guard case let .translation(mb) = m.kind else { return XCTFail() }
        XCTAssertEqual(mb.rect.origin, CGPoint(x: 15, y: 15))
    }

    func testPreferences() {
        let suite = "ChupTranslateTests.\(UUID())"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        let p = Preferences(defaults: d)
        XCTAssertFalse(p.autoTranslate)
        XCTAssertFalse(p.translateTarget.isEmpty)
        p.autoTranslate = true
        p.translateTarget = "ja"
        let q = Preferences(defaults: d)
        XCTAssertTrue(q.autoTranslate)
        XCTAssertEqual(q.translateTarget, "ja")
    }

    func testDefaultTarget() {
        XCTAssertEqual(Preferences.defaultTranslateTarget(preferred: ["en-US", "vi-VN"], supported: ["en", "vi"]), "en")
        XCTAssertEqual(Preferences.defaultTranslateTarget(preferred: ["xx-YY"], supported: ["en", "vi"]), "vi")
        XCTAssertEqual(Preferences.defaultTranslateTarget(preferred: ["zh-Hant-TW"], supported: ["zh-TW", "vi"]), "zh-TW")
    }
}
