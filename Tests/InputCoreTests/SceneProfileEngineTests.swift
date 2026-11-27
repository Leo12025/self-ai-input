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
}
