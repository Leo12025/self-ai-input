import XCTest
@testable import InputCore

final class AIServiceTests: XCTestCase {
    func testParserRecognizesSlashCommands() {
        XCTAssertEqual(AICommandParser.parse("/翻译 你好"), .translate("你好"))
        XCTAssertEqual(AICommandParser.parse("/润色 这段话"), .polish("这段话"))
        XCTAssertEqual(AICommandParser.parse("/码 JS数组去重"), .code("JS数组去重"))
        XCTAssertEqual(AICommandParser.parse("/总结"), .summarize(""))
        XCTAssertEqual(AICommandParser.parse("/写 上线公告"), .reply("上线公告", tone: .concise))
    }

    func testParserRecognizesEqualSignQuestion() {
        XCTAssertEqual(AICommandParser.parse("光速是多少="), .ask("光速是多少"))
        XCTAssertEqual(AICommandParser.parse("=明天天气"), .ask("明天天气"))
    }

    func testParserReturnsNilForPlainText() {
        XCTAssertNil(AICommandParser.parse("普通文本"))
    }

    func testMockServiceReturnsReplySuggestions() async throws {
        let service = MockAIService()
        let result = try await service.run(
            .reply("收到", tone: .empathetic),
            context: AIContext(text: "收到")
        )

        XCTAssertEqual(result.suggestions.count, 3)
        XCTAssertTrue(result.text.contains("收到"))
    }
}
