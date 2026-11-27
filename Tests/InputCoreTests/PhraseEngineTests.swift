import XCTest
@testable import InputCore

final class PhraseEngineTests: XCTestCase {
    func testImmediateExpansionUsesLongestKeyword() {
        let phrases = [
            Phrase(keyword: "ys", expansion: "短匹配"),
            Phrase(keyword: "ysd", expansion: "已收到，谢谢")
        ]
        let engine = PhraseEngine(configuration: InputConfiguration(phrases: phrases))

        let result = engine.expand("好的ysd")

        XCTAssertEqual(result?.matchedKeyword, "ysd")
        XCTAssertEqual(result?.text, "已收到，谢谢")
    }

    func testCursorOffsetIsPreserved() {
        let phrase = Phrase(keyword: "hq", expansion: "好的{cursor}稍后")
        let engine = PhraseEngine(configuration: InputConfiguration(phrases: [phrase]))

        let result = engine.expand("hq")

        XCTAssertEqual(result?.text, "好的稍后")
        XCTAssertEqual(result?.cursorOffset, 2)
    }

    func testAfterDelimiterModeRequiresDelimiter() {
        let phrase = Phrase(keyword: "yx", expansion: "已收到", expansionMode: .afterDelimiter)
        let engine = PhraseEngine(configuration: InputConfiguration(phrases: [phrase]))

        XCTAssertNil(engine.expand("yx"))
        XCTAssertEqual(engine.expand("yx", hasDelimiter: true)?.text, "已收到")
    }

    func testVariableResolverSubstitutesKnownVariables() {
        struct FixedResolver: VariableResolver {
            func value(for name: String) -> String? { name == "date" ? "2026-11-27" : nil }
        }
        let phrase = Phrase(keyword: "rq", expansion: "今天是 {date}，未知 {foo}")
        let engine = PhraseEngine(
            configuration: InputConfiguration(phrases: [phrase]),
            resolver: FixedResolver()
        )

        XCTAssertEqual(engine.expand("rq")?.text, "今天是 2026-11-27，未知 {foo}")
    }
}
