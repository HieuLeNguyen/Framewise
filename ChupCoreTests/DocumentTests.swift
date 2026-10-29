import XCTest
@testable import ChupCore

final class DocumentTests: XCTestCase {
    func testRoundTrip() throws {
        var doc = AnnotationDocument(historyID: UUID(), canvasSize: CGSize(width: 2880, height: 1800))
        doc.crop = CGRect(x: 10, y: 20, width: 300, height: 200)
        doc.rotation = .r270
        doc.flipH = true
        doc.annotations = [Annotation(kind: .rect(CGRect(x: 1, y: 2, width: 3, height: 4)), style: AnnotationStyle())]
        XCTAssertEqual(try AnnotationDocument.decode(doc.encoded()), doc)
    }

    func testCanvasSizeAndCropAreArrays() throws {
        let doc = AnnotationDocument(historyID: UUID(), canvasSize: CGSize(width: 100, height: 50))
        let obj = try JSONSerialization.jsonObject(with: doc.encoded()) as! [String: Any]
        XCTAssertEqual(obj["canvasSize"] as? [Double], [100, 50])
        XCTAssertTrue(obj["crop"] is NSNull)
        XCTAssertEqual(obj["version"] as? Int, 1)
    }

    func testNewerVersionIsRejected() throws {
        var doc = AnnotationDocument(historyID: UUID(), canvasSize: CGSize(width: 10, height: 10))
        doc.version = 2
        XCTAssertThrowsError(try AnnotationDocument.decode(doc.encoded())) { error in
            XCTAssertEqual(error as? AnnotationDocument.DecodeError, .unsupportedVersion(2))
        }
    }
}
