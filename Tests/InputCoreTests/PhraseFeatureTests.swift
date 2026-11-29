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

    func testImporterHandlesBOMQuotedFieldsAndInvalidLinesForSogou() {
        let text = "\u{FEFF}yx,\"已收到,谢谢\",工作\n\n// 注释\n# 注释\n无效行\n\t空关键词\n空值\t\n正常\t值\n"
        let phrases = PhraseImporter.parse(text, format: .sogou)

        XCTAssertEqual(phrases.map(\.keyword), ["yx", "正常"])
        XCTAssertEqual(phrases.map(\.expansion), ["已收到,谢谢", "值"])
        XCTAssertEqual(phrases.map(\.group), ["工作", "导入"])
    }

    func testImporterHandlesBOMQuotedFieldsAndInvalidLinesForRime() {
        let text = "\u{FEFF}你好\tnihao\t100\n\n---\n# 注释\n无效行\n\"你\t好\"\txiexie\t99\n世界\t\t100\n"
        let phrases = PhraseImporter.parse(text, format: .rime)

        XCTAssertEqual(phrases.map(\.keyword), ["nihao", "xiexie"])
        XCTAssertEqual(phrases.map(\.expansion), ["你好", "你\t好"])
        XCTAssertEqual(phrases.map(\.group), ["rime", "rime"])
    }

    func testImporterParsesEspansoBlockScalarsAndSkipsInvalidEntries() {
        let text = "\u{FEFF}" + """
        - trigger: ":multi"
          replace: |
            第一行
            第二行
        - trigger: ":folded"
          replace: >
            第三行
            第四行
        - trigger: broken
          replace:
        - trigger: ":quoted"
          replace: "含:冒号,和逗号"
        随机: 忽略
        - trigger: ":quoted"
          replace: 重复
        """
        let phrases = PhraseImporter.parse(text, format: .espanso)

        XCTAssertEqual(phrases.map(\.keyword), [":multi", ":folded", ":quoted", ":quoted"])
        XCTAssertEqual(
            phrases.map(\.expansion),
            ["第一行\n第二行", "第三行 第四行", "含:冒号,和逗号", "重复"]
        )
        XCTAssertEqual(phrases.map(\.group), ["espanso", "espanso", "espanso", "espanso"])
    }

    func testImporterHandlesBOMAndMalformedRaycastJSON() {
        let text = "\u{FEFF}" + #"{"snippets":[{"name":"sig","text":"此致"},{"snippet":"","content":"空"},{"name":"date","text":42},{"trigger":"hi","replace":"你好"},{"name":null,"text":"忽略"},{"name":"日期","content":"2026-11-30"}]}"#
        let phrases = PhraseImporter.parse(text, format: .raycast)

        XCTAssertEqual(phrases.map(\.keyword), ["sig", "hi", "日期"])
        XCTAssertEqual(phrases.map(\.expansion), ["此致", "你好", "2026-11-30"])

        XCTAssertTrue(PhraseImporter.parse(#"[{"name":"sig","text":"未闭合}]"#, format: .raycast).isEmpty)
        XCTAssertTrue(PhraseImporter.parse("not json", format: .raycast).isEmpty)
        XCTAssertTrue(PhraseImporter.parse(#"{"snippets":"bad"}"#, format: .raycast).isEmpty)
    }

    func testImporterPreservesDuplicateKeywords() {
        let phrases = PhraseImporter.parse("yx\t一\nyx\t二", format: .sogou)

        XCTAssertEqual(phrases.map(\.keyword), ["yx", "yx"])
        XCTAssertEqual(phrases.map(\.expansion), ["一", "二"])
    }

    func testImporterSkipsMalformedInputForAllFormats() {
        let malformed = "\u{FEFF}\n// 注释\n---\n,,,\n\"未闭合\n随机: 文本\n"

        for format in PhraseImportFormat.allCases {
            XCTAssertTrue(PhraseImporter.parse(malformed, format: format).isEmpty, "\(format)")
        }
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
