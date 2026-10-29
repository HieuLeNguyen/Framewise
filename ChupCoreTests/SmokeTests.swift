import XCTest
@testable import ChupCore

final class SmokeTests: XCTestCase {
    func testVersion() {
        XCTAssertEqual(ChupCore.version, "0.1.0")
    }
}
