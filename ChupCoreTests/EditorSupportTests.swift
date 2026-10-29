import XCTest
@testable import ChupCore

final class UndoStackTests: XCTestCase {
    func testUndoRedo() {
        var s = UndoStack(0)
        s.push(1); s.push(2)
        s.undo()
        XCTAssertEqual(s.current, 1)
        s.redo()
        XCTAssertEqual(s.current, 2)
        XCTAssertFalse(s.canRedo)
    }

    func testPushAfterUndoClearsRedo() {
        var s = UndoStack(0)
        s.push(1); s.undo(); s.push(5)
        XCTAssertFalse(s.canRedo)
        s.undo()
        XCTAssertEqual(s.current, 0)
        XCTAssertFalse(s.canUndo)
    }

    func testDuplicatePushIgnored() {
        var s = UndoStack(0)
        s.push(0)
        XCTAssertFalse(s.canUndo)
    }

    func testReplaceCurrentCoalescesIntoOneStep() {
        var s = UndoStack(0)
        s.push(1)
        s.replaceCurrent(2)
        s.replaceCurrent(3)
        XCTAssertEqual(s.current, 3)
        s.undo()
        XCTAssertEqual(s.current, 0)
        s.redo()
        XCTAssertEqual(s.current, 3)
    }

    func testLimit() {
        var s = UndoStack(0, limit: 3)
        for i in 1...10 { s.push(i) }
        var undos = 0
        while s.canUndo { s.undo(); undos += 1 }
        XCTAssertEqual(undos, 2)
        XCTAssertEqual(s.current, 8)
    }
}

final class EditorToolTests: XCTestCase {
    func testShortcuts() {
        XCTAssertEqual(EditorTool(shortcut: "a"), .arrow)
        XCTAssertEqual(EditorTool(shortcut: "V"), .select)
        XCTAssertNil(EditorTool(shortcut: "z"))
        XCTAssertEqual(Set(EditorTool.allCases.map(\.shortcut)).count, 11)
    }

    func testDefaultStyles() {
        XCTAssertEqual(EditorTool.highlight.defaultStyle.color, .yellow)
        XCTAssertEqual(EditorTool.highlight.defaultStyle.width, 20)
        XCTAssertEqual(EditorTool.redact.defaultStyle.color, .black)
    }
}

final class ViewportTransformTests: XCTestCase {
    func testFit() {
        let v = ViewportTransform.fit(image: CGSize(width: 2000, height: 1000), in: CGSize(width: 1000, height: 600), maxZoom: 1)
        XCTAssertEqual(v.zoom, 952.0 / 2000, accuracy: 1e-9)
        // Ảnh nằm giữa view
        let topLeft = v.toView(.zero)
        XCTAssertEqual(topLeft.x, (1000 - 952) / 2, accuracy: 1e-9)
        XCTAssertEqual(topLeft.y, (600 + 476) / 2, accuracy: 1e-9)
    }

    func testFitDoesNotUpscaleBeyondMax() {
        let v = ViewportTransform.fit(image: CGSize(width: 100, height: 100), in: CGSize(width: 1000, height: 1000), maxZoom: 0.5)
        XCTAssertEqual(v.zoom, 0.5)
    }

    func testRoundTripAndZoomAroundAnchor() {
        let v = ViewportTransform(zoom: 0.37, offset: CGPoint(x: 12, y: 700))
        let p = CGPoint(x: 345, y: 678)
        let back = v.toImage(v.toView(p))
        XCTAssertEqual(back.x, p.x, accuracy: 1e-9)
        XCTAssertEqual(back.y, p.y, accuracy: 1e-9)
        let anchor = CGPoint(x: 300, y: 200)
        let z = v.zoomed(by: 2, around: anchor)
        XCTAssertEqual(z.zoom, 0.74, accuracy: 1e-12)
        XCTAssertEqual(z.toImage(anchor).x, v.toImage(anchor).x, accuracy: 1e-9)
        XCTAssertEqual(z.toImage(anchor).y, v.toImage(anchor).y, accuracy: 1e-9)
    }
}
