import XCTest
@testable import InputCore

final class CommandRouterTests: XCTestCase {
    private let router = CommandRouter()

    func testRoutesSlashCommandToAI() {
        XCTAssertEqual(router.route("/翻译 你好"), .ai(.translate("你好")))
    }

    func testRoutesEqualSuffixToAI() {
        XCTAssertEqual(router.route("光速是多少="), .ai(.ask("光速是多少")))
    }

    func testRoutesPhraseExpansion() {
        guard case .phrase(let result) = router.route("yx1") else {
            return XCTFail("Expected phrase route")
        }
        XCTAssertEqual(result.text, "已收到，今天下班前回复")
    }

    func testRoutesPlainText() {
        XCTAssertEqual(router.route("今天开会"), .plain)
    }

    func testBlocksAIInSensitiveField() {
        XCTAssertEqual(router.route("密码=", fieldType: "password"), .blocked(.password))
    }

    func testAllowsLocalPhraseInSensitiveField() {
        guard case .phrase = router.route("yx1", fieldType: "password") else {
            return XCTFail("Local phrase expansion should still work in sensitive fields")
        }
    }

    func testSceneRestrictsAICommandsButNilAppKeepsLegacyBehavior() {
        let configuration = InputConfiguration(
            phrases: [],
            sceneProfiles: [
                SceneProfile(
                    id: "scene",
                    name: "场景",
                    appIdentifiers: ["com.example.scene"],
                    aiCommands: ["/写"]
                )
            ]
        )
        let router = CommandRouter(phraseEngine: PhraseEngine(configuration: configuration))

        XCTAssertEqual(router.route("/翻译 你好", appIdentifier: "com.example.scene"), .plain)
        XCTAssertEqual(router.route("/写 邮件", appIdentifier: "com.example.scene"), .ai(.reply("邮件", tone: .concise)))
        XCTAssertEqual(router.route("/翻译 你好"), .ai(.translate("你好")))
    }
}
