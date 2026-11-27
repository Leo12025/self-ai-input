import XCTest
@testable import InputCore

final class CompositionBufferTests: XCTestCase {
    func testCommitExpandsPhraseAndClearsBuffer() {
        var buffer = CompositionBuffer()
        buffer.append("yx1")

        let result = buffer.commit()

        XCTAssertEqual(result?.text, "已收到，今天下班前回复")
        XCTAssertEqual(buffer.text, "")
    }

    func testDeleteBackwardRemovesLastCharacter() {
        var buffer = CompositionBuffer()
        buffer.append("abc")
        buffer.deleteBackward()

        XCTAssertEqual(buffer.text, "ab")
    }

    func testAfterDelimiterPhraseExpandsOnlyWithDelimiter() {
        let phrase = Phrase(keyword: "yx", expansion: "已收到", expansionMode: .afterDelimiter)
        let engine = PhraseEngine(configuration: InputConfiguration(phrases: [phrase]))
        var buffer = CompositionBuffer(phraseEngine: engine)

        buffer.append("yx")
        let result = buffer.handle(delimiter: " ")

        XCTAssertEqual(result?.text, "已收到")
        XCTAssertEqual(buffer.text, "")
    }

    func testDelimiterAppendsWhenNoPhraseMatches() {
        var buffer = CompositionBuffer()
        buffer.append("hi")

        XCTAssertNil(buffer.handle(delimiter: " "))
        XCTAssertEqual(buffer.text, "hi ")
    }

    func testHandleGestureActionsMutatesBuffer() {
        var buffer = CompositionBuffer()

        _ = buffer.handle(.input("a"))
        XCTAssertEqual(buffer.text, "a")

        _ = buffer.handle(.input("b"))
        XCTAssertEqual(buffer.text, "ab")

        _ = buffer.handle(.deleteBackward)
        XCTAssertEqual(buffer.text, "a")

        _ = buffer.handle(.clearComposition)
        XCTAssertEqual(buffer.text, "")
    }
}
