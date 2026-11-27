import XCTest
@testable import InputCore

final class HotkeyComboTests: XCTestCase {
    func testParsesCtrlShiftA() {
        let combo = HotkeyCombo.parse("ctrl+shift+a")

        XCTAssertEqual(combo?.modifiers, [.control, .shift])
        XCTAssertEqual(combo?.key, "a")
    }

    func testParsesAliasesAndOptionKey() {
        let combo = HotkeyCombo.parse("command + option + v")

        XCTAssertEqual(combo?.modifiers, [.command, .option])
        XCTAssertEqual(combo?.key, "v")
    }

    func testParsesSingleKey() {
        let combo = HotkeyCombo.parse("space")

        XCTAssertEqual(combo?.modifiers, [])
        XCTAssertEqual(combo?.key, "space")
    }

    func testRejectsEmptyString() {
        XCTAssertNil(HotkeyCombo.parse(""))
    }
}
