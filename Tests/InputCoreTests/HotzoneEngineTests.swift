import XCTest
@testable import InputCore

final class HotzoneEngineTests: XCTestCase {
    private let engine = HotzoneEngine()

    func testCandidateBarHit() {
        XCTAssertEqual(engine.zone(at: Point(x: 0.5, y: 0.04)), .candidateBar)
    }

    func testSpaceKeyHit() {
        XCTAssertEqual(engine.zone(at: Point(x: 0.5, y: 0.68)), .space)
    }

    func testLetterKeyHit() {
        XCTAssertEqual(engine.zone(at: Point(x: 0.064, y: 0.19)), .letter("q"))
    }

    func testKeyboardEdgeHasPriorityOverScreenEdge() {
        XCTAssertEqual(engine.zone(at: Point(x: 0.005, y: 0.5)), .keyboardEdgeLeft)
        XCTAssertEqual(engine.zone(at: Point(x: 0.005, y: 0.85)), .screenEdgeLeft)
    }

    func testDynamicExpansionWidensPredictedKey() {
        let before = HotzoneLayout.iPhonePortrait.zones.first {
            if case .letter("q") = $0.zone { return true }
            return false
        }

        let after = HotzoneLayout.iPhonePortrait.expanding(letter: "q", factor: 1.5).zones.first {
            if case .letter("q") = $0.zone { return true }
            return false
        }

        XCTAssertNotNil(before)
        XCTAssertNotNil(after)
        XCTAssertGreaterThan(after!.rect.width, before!.rect.width)
    }

    func testActionsMapToGestureActions() {
        var gesture = GestureStateMachine()

        XCTAssertEqual(
            engine.action(for: .letter("q"), event: .tap(key: ""), gesture: &gesture),
            .input("q")
        )
        XCTAssertEqual(
            engine.action(for: .letter("q"), event: .longPress(key: "q"), elapsed: 0.6, gesture: &gesture),
            .variantPanel("q")
        )
        XCTAssertEqual(
            engine.action(for: .space, event: .longPress(key: "space"), elapsed: 0.6, gesture: &gesture),
            .trackpad
        )
        XCTAssertEqual(
            engine.action(
                for: .delete,
                event: .swipe(key: "delete", direction: .left),
                gesture: &gesture
            ),
            .clearComposition
        )

        var freshGesture = GestureStateMachine()
        XCTAssertEqual(
            engine.action(for: .delete, event: .tap(key: "delete"), gesture: &freshGesture),
            .deleteBackward
        )
    }
}
