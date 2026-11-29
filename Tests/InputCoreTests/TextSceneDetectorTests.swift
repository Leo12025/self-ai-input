import XCTest
@testable import InputCore

final class TextSceneDetectorTests: XCTestCase {
    func testDetectsCodeText() {
        XCTAssertEqual(TextSceneDetector.detect(in: "func login() { let x = 1; }"), .code)
        XCTAssertEqual(TextSceneDetector.detect(in: "SELECT id FROM users"), .code)
        XCTAssertEqual(TextSceneDetector.detect(in: "git status"), .code)
    }

    func testDetectsWorkText() {
        XCTAssertEqual(TextSceneDetector.detect(in: "请确认邮件方案"), .work)
        XCTAssertEqual(TextSceneDetector.detect(in: "会议纪要"), .work)
        XCTAssertEqual(TextSceneDetector.detect(in: "deadline 是周五，请跟进项目"), .work)
    }

    func testDetectsChatText() {
        XCTAssertEqual(TextSceneDetector.detect(in: "你好，在吗？"), .chat)
        XCTAssertEqual(TextSceneDetector.detect(in: "哈哈😊"), .chat)
        XCTAssertEqual(TextSceneDetector.detect(in: "晚安"), .chat)
    }

    func testEmptyAndUnmatchedTextReturnNil() {
        XCTAssertNil(TextSceneDetector.detect(in: ""))
        XCTAssertNil(TextSceneDetector.detect(in: "今天天气不错"))
    }

    func testTieUsesCodeThenWorkThenChatPriority() {
        XCTAssertEqual(TextSceneDetector.detect(in: "func 邮件 你好"), .code)
        XCTAssertEqual(TextSceneDetector.detect(in: "邮件 你好"), .work)
    }
}
