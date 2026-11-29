import XCTest
@testable import InputCore

final class CrossProcessConfigNotificationTests: XCTestCase {
    func testDarwinNameIsStableAndSeparateFromLocalName() {
        XCTAssertEqual(
            ConfigDidChangeNotification.darwinName,
            "com.leo12025.inputmethod.config.didchange.darwin"
        )
        XCTAssertNotEqual(
            ConfigDidChangeNotification.darwinName,
            ConfigDidChangeNotification.name.rawValue
        )
    }

    func testObserverReceivesCrossProcessPostOnMainQueueAndLocalPostIsPreserved() {
        let handlerCalled = expectation(description: "Darwin observer handler called")
        let localPosted = expectation(forNotification: ConfigDidChangeNotification.name, object: nil)
        let observer = ConfigDidChangeNotification.observeCrossProcess(on: .main) {
            XCTAssertTrue(Thread.isMainThread)
            handlerCalled.fulfill()
        }

        ConfigDidChangeNotification.postCrossProcess()
        wait(for: [handlerCalled, localPosted], timeout: 3.0)
        observer.cancel()
    }

    func testCancelledObserverDoesNotReceiveLaterPosts() {
        let unexpected = expectation(description: "cancelled observer must not fire")
        unexpected.isInverted = true
        var observer: ConfigCrossProcessObserver? = ConfigDidChangeNotification.observeCrossProcess(on: .main) {
            unexpected.fulfill()
        }
        observer?.cancel()
        observer = nil

        ConfigDidChangeNotification.postCrossProcess()
        wait(for: [unexpected], timeout: 0.5)
    }

    func testPostMethodsDoNotCrashWithoutObserver() {
        ConfigDidChangeNotification.post()
        ConfigDidChangeNotification.postCrossProcess()
    }
}
