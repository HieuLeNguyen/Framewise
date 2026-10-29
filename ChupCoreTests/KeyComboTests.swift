import XCTest
import Carbon
@testable import ChupCore

/// Đối chiếu với hằng số của Carbon để bắt lỗi gõ nhầm mã phím.
final class KeyComboTests: XCTestCase {
    func testCombosMatchCarbonConstants() {
        let cmdShift = UInt32(cmdKey | shiftKey)
        XCTAssertEqual(KeyCombo.fullScreen, KeyCombo(keyCode: UInt32(kVK_ANSI_3), modifiers: cmdShift))
        XCTAssertEqual(KeyCombo.region, KeyCombo(keyCode: UInt32(kVK_ANSI_4), modifiers: cmdShift))
        XCTAssertEqual(KeyCombo.toolbar, KeyCombo(keyCode: UInt32(kVK_ANSI_5), modifiers: cmdShift))
    }
}
