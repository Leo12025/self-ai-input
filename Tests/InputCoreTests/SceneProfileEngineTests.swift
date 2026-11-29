import XCTest
@testable import InputCore

final class SceneProfileEngineTests: XCTestCase {
    private let engine = SceneProfileEngine()

    func testMatchesIDEByExactIdentifier() {
        XCTAssertEqual(engine.profile(for: "com.microsoft.VSCode").id, "code")
    }

    func testMatchesWildcardIdentifier() {
        XCTAssertEqual(engine.profile(for: "com.jetbrains.AppCode").id, "code")
    }

    func testMatchesChatApp() {
        XCTAssertEqual(engine.profile(for: "com.tencent.xin").id, "chat")
    }

    func testFallsBackForUnknownApp() {
        XCTAssertEqual(engine.profile(for: "com.unknown.app").id, "default")
        XCTAssertEqual(engine.profile(for: nil).id, "default")
    }

    func testAppliesProfileToneToReplyCommand() {
        let command = engine.apply(
            to: .reply("收到", tone: .empathetic),
            appIdentifier: "com.apple.mail"
        )

        XCTAssertEqual(command, .reply("收到", tone: .formal))
    }

    func testLeavesNonReplyCommandsUnchanged() {
        let command = AICommand.ask("明天天气")

        XCTAssertEqual(engine.apply(to: command, appIdentifier: "com.apple.mail"), command)
    }

    func testPhraseGroupUsesSceneAndFallsBackToDefault() {
        let phrases = [
            Phrase(keyword: "yx1", expansion: "默认短语", group: "默认"),
            Phrase(keyword: "yx1", expansion: "场景短语", group: "场景")
        ]
        let configuration = InputConfiguration(
            phrases: phrases,
            sceneProfiles: [
                SceneProfile(
                    id: "scene",
                    name: "场景",
                    appIdentifiers: ["com.example.scene"],
                    phraseGroup: "场景"
                )
            ]
        )
        let phraseEngine = PhraseEngine(configuration: configuration)

        XCTAssertEqual(
            phraseEngine.expand("yx1", appIdentifier: "com.example.scene")?.text,
            "场景短语"
        )
        XCTAssertEqual(
            phraseEngine.expand("yx1", appIdentifier: "com.unknown.app")?.text,
            "默认短语"
        )
    }

    func testMissingSceneGroupFallsBackToDefaultPhrases() {
        let configuration = InputConfiguration(
            phrases: [Phrase(keyword: "yx1", expansion: "默认短语", group: "默认")],
            sceneProfiles: [
                SceneProfile(
                    id: "empty",
                    name: "空组",
                    appIdentifiers: ["com.example.empty"],
                    phraseGroup: "不存在的组"
                )
            ]
        )

        XCTAssertEqual(
            PhraseEngine(configuration: configuration)
                .expand("yx1", appIdentifier: "com.example.empty")?.text,
            "默认短语"
        )
    }

    func testAllowedAICommandsAndEmptyListMeansUnrestricted() {
        let restricted = SceneProfileEngine(profiles: [
            SceneProfile(
                id: "scene",
                name: "场景",
                appIdentifiers: ["com.example.scene"],
                aiCommands: ["/写"]
            )
        ])

        XCTAssertEqual(restricted.allowedAICommands(for: "com.example.scene"), ["/写"])
        XCTAssertTrue(restricted.isAICommandAllowed("/写 邮件", appIdentifier: "com.example.scene"))
        XCTAssertFalse(restricted.isAICommandAllowed("/翻译 你好", appIdentifier: "com.example.scene"))
        XCTAssertTrue(restricted.isAICommandAllowed("/翻译 你好", appIdentifier: "com.unknown.app"))
    }
}
