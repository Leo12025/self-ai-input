import XCTest
@testable import InputCore

final class SettingsDeepLinkTests: XCTestCase {
    private func parsed(
        _ string: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> SettingsDeepLink? {
        guard let url = URL(string: string) else {
            XCTFail("测试 URL 无效: \(string)", file: file, line: line)
            return nil
        }
        return SettingsDeepLink.parse(url)
    }

    private func assertAction(
        _ expected: SettingsDeepLink.Action,
        _ string: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(parsed(string, file: file, line: line)?.action, expected, file: file, line: line)
    }

    func testParsesKnownActionsAndAliases() {
        assertAction(.askAI, "inputmethod://settings?action=ai")
        assertAction(.askAI, "inputmethod://settings?action=askai")
        assertAction(.privacyMode, "inputmethod://settings?action=privacy")
        assertAction(.privacyMode, "inputmethod://settings?action=privacyMode")
        assertAction(.openSettings, "inputmethod://settings?action=open")
        assertAction(.openSettings, "inputmethod://settings?action=settings")
        assertAction(.openSettings, "inputmethod://settings?action=openSettings")
        assertAction(.script(id: "translate"), "inputmethod://settings?action=script&id=translate")
    }

    func testParsesHostAndPathForms() {
        assertAction(.askAI, "inputmethod://settings?action=ai")
        assertAction(.askAI, "inputmethod:///settings?action=ai")
    }

    func testParsesEncodedScriptID() {
        assertAction(
            .script(id: "翻译 你好"),
            "inputmethod://settings?action=script%3D%E7%BF%BB%E8%AF%91%20%E4%BD%A0%E5%A5%BD"
        )
        assertAction(.script(id: "my script"), "inputmethod://settings?action=script&scriptid=my%20script")
        assertAction(.script(id: "abc"), "inputmethod://settings?action=script:abc")
    }

    func testRejectsInvalidScheme() {
        XCTAssertNil(parsed("https://settings?action=ai"))
        XCTAssertNil(parsed("inputmethodx://settings?action=ai"))
    }

    func testRejectsInvalidHostOrPath() {
        XCTAssertNil(parsed("inputmethod://wrong/other?action=ai"))
        XCTAssertNil(parsed("inputmethod:///other?action=ai"))
    }

    func testDefaultsToOpenSettingsWithoutAction() {
        assertAction(.openSettings, "inputmethod://settings")
        assertAction(.openSettings, "inputmethod://settings?action=")
        assertAction(.openSettings, "inputmethod://settings?foo=bar")
    }

    func testUnknownActionBecomesScriptID() {
        assertAction(.script(id: "my-custom"), "inputmethod://settings?action=my-custom")
        assertAction(.script(id: "custom"), "inputmethod://settings?action=%20custom%20")
    }

    func testEmptyScriptIDReturnsNil() {
        XCTAssertNil(parsed("inputmethod://settings?action=script"))
        XCTAssertNil(parsed("inputmethod://settings?action=script&id=%20%20"))
        XCTAssertNil(parsed("inputmethod://settings?action=script%3D"))
    }

    func testTokenIsUniqueForEveryCreation() {
        let url = URL(string: "inputmethod://settings?action=ai")!
        let first = SettingsDeepLink.parse(url)
        let second = SettingsDeepLink.parse(url)
        XCTAssertNotNil(first)
        XCTAssertNotNil(second)
        XCTAssertNotEqual(first?.token, second?.token)
        XCTAssertNotEqual(
            SettingsDeepLink(action: .openSettings).token,
            SettingsDeepLink(action: .openSettings).token
        )
    }
}
