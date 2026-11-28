import XCTest
@testable import InputCore

final class ScriptEngineTests: XCTestCase {
    func testAllStepsProduceOrderedResults() async throws {
        let script = InputScript(
            name: "日报",
            trigger: "rb",
            steps: [
                .insert(text: "开头"),
                .ai(command: "/翻译 你好"),
                .delay(milliseconds: 5_000),
                .nextField,
                .copy,
                .clearContext
            ]
        )
        let engine = ScriptEngine(maximumDelayMilliseconds: 10)
        let started = Date()

        let results = try await engine.run(script, context: AIContext(), aiService: MockAIService())

        XCTAssertEqual(results.count, 5)
        XCTAssertEqual(results[0].text, "开头")
        XCTAssertEqual(results[0].actionHints, [.insert])
        XCTAssertTrue(results[1].text.contains("翻译结果"))
        XCTAssertTrue(results[2].isNextField)
        XCTAssertTrue(results[3].isCopy)
        XCTAssertTrue(results[4].isClearContext)
        XCTAssertLessThan(Date().timeIntervalSince(started), 1.0, "delay 必须被上限截断")
    }

    func testInvalidAICommandThrows() async throws {
        let script = InputScript(name: "坏脚本", trigger: "bad", steps: [.ai(command: "普通文本")])
        let engine = ScriptEngine()

        do {
            _ = try await engine.run(script, context: AIContext(), aiService: MockAIService())
            XCTFail("Expected invalid command failure")
        } catch ScriptEngineError.invalidAICommand(let command) {
            XCTAssertEqual(command, "普通文本")
        }
    }
}
