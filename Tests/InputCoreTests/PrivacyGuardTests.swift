import XCTest
@testable import InputCore

final class PrivacyGuardTests: XCTestCase {
    private let guardRail = PrivacyGuard()

    func testPasswordFieldBlocksCloud() {
        let decision = guardRail.canUseCloud(text: "anything", fieldType: "password")

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.blockedCategory, .password)
    }

    func testVerificationCodeFieldBlocksCloud() {
        let decision = guardRail.canUseCloud(text: "123456", fieldType: "验证码")

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.blockedCategory, .verificationCode)
    }

    func testIDCardNumberBlocksCloud() {
        let decision = guardRail.canUseCloud(text: "身份证 110101199003071234")

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.blockedCategory, .idCard)
    }

    func testValidBankCardNumberBlocksCloud() {
        let decision = guardRail.canUseCloud(text: "卡号 4111111111111111")

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.blockedCategory, .bankCard)
    }

    func testNormalTextAllowed() {
        let decision = guardRail.canUseCloud(text: "明天下午三点开会")

        XCTAssertTrue(decision.allowed)
        XCTAssertNil(decision.blockedCategory)
    }
}
