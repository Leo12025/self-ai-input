import XCTest
@testable import InputCore

final class PrivacyFeatureTests: XCTestCase {
    func testFieldTypeDetectorInfersFromTextAndBundleID() {
        XCTAssertEqual(FieldTypeDetector.detect(text: "请输入密码", appIdentifier: nil), "password")
        XCTAssertEqual(FieldTypeDetector.detect(text: "验证码", appIdentifier: nil), "verificationCode")
        XCTAssertEqual(FieldTypeDetector.detect(text: "身份证号", appIdentifier: nil), "idCard")
        XCTAssertEqual(FieldTypeDetector.detect(text: "", appIdentifier: "com.example.bankapp"), "bankCard")
        XCTAssertNil(FieldTypeDetector.detect(text: "今天天气不错", appIdentifier: "com.example.notes"))
    }

    func testPrivacyGuardUsesDetectedFieldType() {
        let guardRail = PrivacyGuard()

        let detected = guardRail.canUseCloud(
            text: "普通文本",
            fieldType: nil,
            detectedFieldType: "idCard"
        )
        XCTAssertFalse(detected.allowed)
        XCTAssertEqual(detected.blockedCategory, .idCard)

        let explicit = guardRail.canUseCloud(
            text: "普通文本",
            fieldType: "password",
            detectedFieldType: nil
        )
        XCTAssertEqual(explicit.blockedCategory, .password)

        let allowed = guardRail.canUseCloud(
            text: "明天下午开会",
            fieldType: nil,
            detectedFieldType: nil
        )
        XCTAssertTrue(allowed.allowed)
    }
}
