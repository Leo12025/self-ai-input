import XCTest
@testable import InputCore

final class GestureStateMachineTests: XCTestCase {
    func testPlainTapInputsKey() {
        var machine = GestureStateMachine()

        XCTAssertEqual(machine.handle(.tap(key: "a")), .input("a"))
    }

    func testDoubleTapShiftLocksCaps() {
        var machine = GestureStateMachine()

        XCTAssertEqual(machine.handle(.doubleTap(key: "shift")), .capsLock)
        XCTAssertEqual(machine.handle(.doubleTap(key: "space")), .input(". "))
    }

    func testLongPressSpaceEntersTrackpadAndSelection() {
        var machine = GestureStateMachine()

        XCTAssertEqual(machine.handle(.longPress(key: "space"), elapsed: 0.1), .none)
        XCTAssertEqual(machine.handle(.longPress(key: "space"), elapsed: 0.6), .trackpad)
        XCTAssertEqual(machine.handle(.move(dx: 12, dy: -3)), .cursorMove(dx: 12, dy: -3))
        XCTAssertEqual(machine.handle(.secondFingerDown), .selection)
        XCTAssertEqual(machine.handle(.tap(key: "a")), .aiPanel)

        _ = machine.handle(.release)
        XCTAssertEqual(machine.handle(.tap(key: "a")), .input("a"))
    }

    func testLongPressOtherKeyOpensVariantPanel() {
        var machine = GestureStateMachine()

        XCTAssertEqual(machine.handle(.longPress(key: "e"), elapsed: 0.6), .variantPanel("e"))
    }

    func testSwipeDeleteLeftClearsComposition() {
        var machine = GestureStateMachine()

        XCTAssertEqual(machine.handle(.swipe(key: "delete", direction: .left)), .clearComposition)
    }
}
