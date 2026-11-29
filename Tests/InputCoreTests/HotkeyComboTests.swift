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

    func testPostfixModifierMatchesPrefixModifier() {
        XCTAssertEqual(HotkeyCombo.parse("a+ctrl"), HotkeyCombo.parse("ctrl+a"))
        XCTAssertEqual(
            HotkeyCombo.parse("m + shift + ctrl"),
            HotkeyCombo(modifiers: [.control, .shift], key: "m")
        )
    }

    func testRejectsEmptyKeyAndAmbiguousKeys() {
        XCTAssertNil(HotkeyCombo.parse("ctrl+"))
        XCTAssertNil(HotkeyCombo.parse("+"))
        XCTAssertNil(HotkeyCombo.parse("a+b+ctrl"))
    }

    func testKeyNamePreservesLegacyMappings() {
        XCTAssertEqual(HotkeyCombo.keyName(for: 0), "a")
        XCTAssertEqual(HotkeyCombo.keyName(for: 35), "p")
        XCTAssertEqual(HotkeyCombo.keyName(for: 49), "space")
    }

    func testKeyNameCoversLettersDigitsPunctuationAndSpecialKeys() {
        XCTAssertEqual(HotkeyCombo.keyName(for: 46), "m")
        XCTAssertEqual(HotkeyCombo.keyName(for: 29), "0")
        XCTAssertEqual(HotkeyCombo.keyName(for: 43), ",")
        XCTAssertEqual(HotkeyCombo.keyName(for: 47), ".")
        XCTAssertEqual(HotkeyCombo.keyName(for: 53), "escape")
        XCTAssertEqual(HotkeyCombo.keyName(for: 123), "left")
        XCTAssertEqual(HotkeyCombo.keyName(for: 126), "up")
        XCTAssertEqual(HotkeyCombo.keyName(for: 122), "f1")
        XCTAssertEqual(HotkeyCombo.keyName(for: 82), "keypad0")
        XCTAssertEqual(HotkeyCombo.keyName(for: 999), "key999")
    }
}
