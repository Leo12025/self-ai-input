import XCTest
@testable import InputCore

final class PinyinEngineTests: XCTestCase {
    private let engine = PinyinEngine()

    func testCommonWordsRankFirst() {
        XCTAssertEqual(engine.candidates(for: "nihao").first, "你好")
        XCTAssertEqual(engine.candidates(for: "xiexie").first, "谢谢")
        XCTAssertEqual(engine.candidates(for: "zhongwen").first, "中文")
    }

    func testIgnoresSpacesApostrophesAndToneNumbers() {
        XCTAssertEqual(engine.candidates(for: "wo ai ni").first, "我爱你")
        XCTAssertEqual(engine.candidates(for: "wo'aini").first, "我爱你")
        XCTAssertEqual(engine.candidates(for: "ni3 hao3").first, "你好")
    }

    func testSegmentsAndComposesUnknownPhrase() {
        let candidates = engine.candidates(for: "nihaoma")
        XCTAssertEqual(candidates.first, "你好吗")
        XCTAssertEqual(engine.candidates(for: "xianzai").first, "现在")
    }

    func testUmlautAndVSpelling() {
        XCTAssertTrue(engine.candidates(for: "lv").contains("绿"))
        XCTAssertTrue(engine.candidates(for: "lü").contains("绿"))
        XCTAssertTrue(engine.candidates(for: "lu:").contains("绿"))
    }

    func testAmbiguousSyllableExposesCommonCharacters() {
        let candidates = engine.candidates(for: "xian")
        XCTAssertTrue(candidates.contains("先"))
        XCTAssertTrue(candidates.contains("线"))
        XCTAssertTrue(candidates.contains("县"))
    }

    func testUnknownPinyinHasNoCandidates() {
        XCTAssertTrue(engine.candidates(for: "zzzzq").isEmpty)
    }

    func testCandidatesAreUnique() {
        let candidates = engine.candidates(for: "nihao")
        XCTAssertEqual(candidates.count, Set(candidates).count)
    }

    func testCustomDictionary() {
        let custom = PinyinEngine(dictionary: ["ni": ["你", "尼"], "hao": ["好"]])
        XCTAssertEqual(custom.candidates(for: "nihao").first, "你好")
    }
}
