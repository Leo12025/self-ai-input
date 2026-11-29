import Foundation
import XCTest
@testable import InputCore

final class WubiCodeTableTests: XCTestCase {
    func testParseThreeFormatsAndLowercaseCodes() {
        let text = """
        GG\t五王
        dd 大小
        ss: 林森
        qq：金
        """
        let table = WubiCodeTable.parse(text)
        XCTAssertEqual(table["gg"], ["五", "王"])
        XCTAssertEqual(table["dd"], ["大", "小"])
        XCTAssertEqual(table["ss"], ["林", "森"])
        XCTAssertEqual(table["qq"], ["金"])
    }

    func testParseSkipsCommentsInvalidLinesAndBOM() {
        let text = "\u{FEFF}# 整行注释\n\nGG\t五五王   # 行尾注释\n123\t无效\ngg五\nzz\t\nqq: 金\n"
        let table = WubiCodeTable.parse(text)
        XCTAssertEqual(Set(table.keys), Set(["gg", "qq"]))
        XCTAssertEqual(table["gg"], ["五", "王"])
        XCTAssertEqual(table["qq"], ["金"])
        XCTAssertNil(table["123"])
        XCTAssertNil(table["zz"])
    }

    func testParseFileURLFeedsWubiEngine() throws {
        let text = "\u{FEFF}gg\t五\nWEQI 你\n"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("wubi-table-\(UUID().uuidString).txt")
        try text.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }

        let table = try WubiCodeTable.parse(fileURL: url)
        XCTAssertEqual(table["gg"], ["五"])
        XCTAssertEqual(table["weqi"], ["你"])

        let engine = PinyinEngine(scheme: .wubi, wubiDictionary: table)
        XCTAssertEqual(engine.candidates(for: "weqi").first, "你")
    }
}
