import XCTest
@testable import InputCore

final class InputSchemeTests: XCTestCase {
    func testFullPinyinRegression() {
        let engine = PinyinEngine()
        XCTAssertEqual(engine.candidates(for: "nihao").first, "你好")
        XCTAssertEqual(engine.candidates(for: "xiexie").first, "谢谢")
        XCTAssertEqual(engine.candidates(for: "zhongwen").first, "中文")

        let explicit = PinyinEngine(scheme: .pinyin)
        XCTAssertEqual(explicit.candidates(for: "nihao").first, "你好")
    }

    func testShuangpinCommonWords() {
        let engine = PinyinEngine(scheme: .shuangpin)
        // 微软风格：你好 ni+hk(hao)，谢谢 xx(xie)+xx(xie)，中文 vs(zhong)+wf(wen)。
        XCTAssertEqual(engine.candidates(for: "nihk").first, "你好")
        XCTAssertEqual(engine.candidates(for: "xxxx").first, "谢谢")
        XCTAssertEqual(engine.candidates(for: "vswf").first, "中文")
        // `;` 是 ing 韵母键：m; -> ming。
        XCTAssertTrue(engine.candidates(for: "m;").contains("明"))
    }

    func testShuangpinUnknownCodeHasNoCandidates() {
        let engine = PinyinEngine(scheme: .shuangpin)
        XCTAssertTrue(engine.candidates(for: "abc").isEmpty)
        XCTAssertTrue(engine.candidates(for: "kq").isEmpty)
    }

    func testWubiLevelOneShortCodes() {
        let engine = PinyinEngine(scheme: .wubi)
        XCTAssertEqual(engine.candidates(for: "g").first, "一")
        XCTAssertEqual(engine.candidates(for: "d").first, "在")
        XCTAssertEqual(engine.candidates(for: "r").first, "的")
        XCTAssertEqual(engine.candidates(for: "q").first, "我")
        XCTAssertEqual(engine.candidates(for: "gg").first, "五")
    }

    func testWubiInjectedDictionaryAndUniqueCandidates() {
        let engine = PinyinEngine(
            scheme: .wubi,
            wubiDictionary: ["wqiy": ["你", "你"], "zzn": ["自定义词"]]
        )
        XCTAssertEqual(engine.candidates(for: "wqiy").first, "你")
        let prefixCandidates = engine.candidates(for: "zz")
        XCTAssertEqual(prefixCandidates.first, "自定义词")
        XCTAssertEqual(prefixCandidates.count, Set(prefixCandidates).count)
        XCTAssertTrue(engine.candidates(for: "zzzz").isEmpty)
    }

    func testConfigurationSchemeDefaultsAndRoundTrip() throws {
        let decoder = JSONDecoder()
        let legacy = try decoder.decode(InputConfiguration.self, from: Data("{}".utf8))
        XCTAssertEqual(legacy.inputScheme, .pinyin)

        let unknown = try decoder.decode(
            InputConfiguration.self,
            from: Data(#"{"inputScheme":"unknown"}"#.utf8)
        )
        XCTAssertEqual(unknown.inputScheme, .pinyin)

        var configuration = InputConfiguration.default
        configuration.inputScheme = .wubi
        let data = try JSONEncoder().encode(configuration)
        let restored = try decoder.decode(InputConfiguration.self, from: data)
        XCTAssertEqual(restored.inputScheme, .wubi)
    }
}
