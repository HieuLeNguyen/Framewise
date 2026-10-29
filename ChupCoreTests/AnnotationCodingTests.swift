import XCTest
@testable import ChupCore

final class AnnotationCodingTests: XCTestCase {
    private func roundTrip(_ a: Annotation) throws -> Annotation {
        try JSONDecoder().decode(Annotation.self, from: JSONEncoder().encode(a))
    }

    private func make(_ kind: Annotation.Kind) -> Annotation {
        var style = AnnotationStyle()
        style.color = .blue
        style.width = 9
        return Annotation(id: UUID(), kind: kind, style: style)
    }

    func testEveryKindRoundTrips() throws {
        let kinds: [Annotation.Kind] = [
            .arrow(from: CGPoint(x: 1, y: 2), to: CGPoint(x: 30, y: 40)),
            .line(from: CGPoint(x: 5, y: 6), to: CGPoint(x: 7, y: 8)),
            .rect(CGRect(x: 10, y: 20, width: 30, height: 40)),
            .ellipse(CGRect(x: 1, y: 2, width: 3, height: 4)),
            .pen([CGPoint(x: 0, y: 0), CGPoint(x: 1.5, y: 2.5), CGPoint(x: 3, y: 1)]),
            .highlight([CGPoint(x: 0, y: 10), CGPoint(x: 100, y: 10)]),
            .text(origin: CGPoint(x: 12, y: 34), string: "Lỗi đăng nhập\nDòng 2"),
            .counter(center: CGPoint(x: 50, y: 60), number: 3),
            .redact(CGRect(x: 0, y: 0, width: 80, height: 20)),
        ]
        for kind in kinds {
            let a = make(kind)
            XCTAssertEqual(try roundTrip(a), a, "\(kind)")
        }
    }

    func testArrowJSONShape() throws {
        let a = make(.arrow(from: CGPoint(x: 1, y: 2), to: CGPoint(x: 3, y: 4)))
        let obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(a)) as! [String: Any]
        XCTAssertEqual(Set(obj.keys), ["type", "id", "from", "to", "style"])
        XCTAssertEqual(obj["type"] as? String, "arrow")
        XCTAssertEqual(obj["from"] as? [Double], [1, 2])
    }

    func testUnknownTypeIsPreserved() throws {
        let json = #"{"type":"spotlight","id":"6006DD8D-106E-4A2E-8389-B1B027151929","rect":[1,2,3,4],"style":{"width":2},"extra":true}"#
        let a = try JSONDecoder().decode(Annotation.self, from: Data(json.utf8))
        guard case .unknown = a.kind else { return XCTFail("phải là .unknown") }
        XCTAssertEqual(a.id.uuidString, "6006DD8D-106E-4A2E-8389-B1B027151929")
        let back = try JSONSerialization.jsonObject(with: JSONEncoder().encode(a)) as! NSDictionary
        let original = try JSONSerialization.jsonObject(with: Data(json.utf8)) as! NSDictionary
        XCTAssertEqual(back, original)
    }

    func testRGBAEncodesAsArray() throws {
        let data = try JSONEncoder().encode(RGBA(r: 1, g: 0.25, b: 0.5, a: 1))
        XCTAssertEqual(try JSONSerialization.jsonObject(with: data) as? [Double], [1, 0.25, 0.5, 1])
    }

    func testStyleMissingKeysUsesDefaults() throws {
        let style = try JSONDecoder().decode(AnnotationStyle.self, from: Data(#"{"color":[0,0,1,1],"width":3}"#.utf8))
        XCTAssertEqual(style.color, RGBA(r: 0, g: 0, b: 1, a: 1))
        XCTAssertEqual(style.width, 3)
        XCTAssertEqual(style.fontSize, AnnotationStyle().fontSize)
        XCTAssertEqual(style.redactMode, .pixelate)
        XCTAssertTrue(style.shadow)
    }
}
