import XCTest
@testable import InputCore

final class PhraseFeatureTests: XCTestCase {
    func testRegexPhraseMatchesPattern() {
        let phrase = Phrase(keyword: #"#\d{3}"#, expansion: "订单号", isRegex: true)
        let engine = PhraseEngine(configuration: InputConfiguration(phrases: [phrase]))

        XCTAssertEqual(engine.expand("订单 #123")?.text, "订单号")
        XCTAssertNil(engine.expand("订单 abc"))
    }

    func testPhrasePrefixIsRequired() {
        var configuration = InputConfiguration(phrases: [
            Phrase(keyword: "yx", expansion: "已收到")
        ])
        configuration.phrasePrefix = "/"
        let engine = PhraseEngine(configuration: configuration)

        XCTAssertEqual(engine.expand("/yx")?.text, "已收到")
        XCTAssertNil(engine.expand("yx"))
    }

    func testDollarVariablesAndCustomVariables() throws {
        var configuration = InputConfiguration(phrases: [
            Phrase(keyword: "rq", expansion: "日期 ${date} 时间 {time} 姓名 {name} ${name}")
        ])
        configuration.customVariables = ["name": "小明"]
        let engine = PhraseEngine(configuration: configuration)

        let text = try XCTUnwrap(engine.expand("rq")?.text)
        XCTAssertFalse(text.contains("${"))
        XCTAssertFalse(text.contains("{date}"))
        XCTAssertFalse(text.contains("{time}"))
        XCTAssertTrue(text.contains("小明"))
        XCTAssertEqual(text.components(separatedBy: "小明").count - 1, 2)
    }

    func testImporterParsesSogou() {
        let text = "yx1\t已收到\t工作\nysd,谢谢\n# 跳过注释"
        let phrases = PhraseImporter.parse(text, format: .sogou)

        XCTAssertEqual(phrases.count, 2)
        XCTAssertEqual(phrases[0].keyword, "yx1")
        XCTAssertEqual(phrases[0].expansion, "已收到")
        XCTAssertEqual(phrases[0].group, "工作")
        XCTAssertEqual(phrases[1].keyword, "ysd")
    }

    func testImporterParsesRime() {
        let text = "你好\tnihao\t100\n谢谢\txiexie\t99\n---\n"
        let phrases = PhraseImporter.parse(text, format: .rime)

        XCTAssertEqual(phrases.count, 2)
        XCTAssertEqual(phrases[0].keyword, "nihao")
        XCTAssertEqual(phrases[0].expansion, "你好")
    }

    func testImporterParsesEspanso() {
        let text = """
        - trigger: :hello
          replace: Hello!
        - trigger: ":bye"
          replace: "Goodbye!"
        """
        let phrases = PhraseImporter.parse(text, format: .espanso)

        XCTAssertEqual(phrases.count, 2)
        XCTAssertEqual(phrases[0].keyword, ":hello")
        XCTAssertEqual(phrases[0].expansion, "Hello!")
        XCTAssertEqual(phrases[1].keyword, ":bye")
        XCTAssertEqual(phrases[1].expansion, "Goodbye!")
    }

    func testImporterParsesRaycast() {
        let text = #"[{"name":"sig","text":"此致"},{"snippet":"date","content":"2026-11-28"}]"#
        let phrases = PhraseImporter.parse(text, format: .raycast)

        XCTAssertEqual(phrases.count, 2)
        XCTAssertEqual(phrases[0].keyword, "sig")
        XCTAssertEqual(phrases[0].expansion, "此致")
        XCTAssertEqual(phrases[1].keyword, "date")
        XCTAssertEqual(phrases[1].expansion, "2026-11-28")
    }

    func testCommitOrAppendUsesAfterDelimiterEngine() {
        let phrase = Phrase(keyword: "yx", expansion: "已收到", expansionMode: .afterDelimiter)
        let engine = PhraseEngine(configuration: InputConfiguration(phrases: [phrase]))
        var buffer = CompositionBuffer(phraseEngine: engine)

        buffer.append("yx")
        XCTAssertEqual(buffer.commitOrAppend(delimiter: " ")?.text, "已收到")
        XCTAssertEqual(buffer.text, "")

        buffer.append("hi")
        XCTAssertNil(buffer.commitOrAppend(delimiter: " "))
        XCTAssertEqual(buffer.text, "hi ")
    }
}
