import XCTest
@testable import InputCore

final class MultimodalFeatureTests: XCTestCase {
    func testRecognitionResultCarriesSourceAndLocale() {
        let result = RecognitionResult(
            text: "你好",
            source: .screenSelection,
            localeIdentifier: "zh-CN",
            confidence: 0.92
        )

        XCTAssertEqual(result.text, "你好")
        XCTAssertEqual(result.source, .screenSelection)
        XCTAssertEqual(result.localeIdentifier, "zh-CN")
        XCTAssertEqual(result.confidence, 0.92)
    }

    func testLegacyConfigurationGetsDefaultMultimodalSettings() throws {
        let configuration = try JSONDecoder().decode(InputConfiguration.self, from: Data("{}".utf8))

        XCTAssertTrue(configuration.multimodal.enabled)
        XCTAssertTrue(configuration.multimodal.preferOnDeviceRecognition)
        XCTAssertTrue(configuration.multimodal.showAIpanelAfterRecognition)
        XCTAssertNil(configuration.multimodal.localeIdentifier)
    }

    func testUpdateMultimodalPersists() async throws {
        let store = InMemoryConfigStore()
        let manager = ConfigManager(store: store)

        _ = try await manager.updateMultimodal(
            enabled: false,
            localeIdentifier: .some("zh-CN"),
            preferOnDeviceRecognition: false,
            showAIpanelAfterRecognition: false
        )

        let loaded = try await store.load()
        XCTAssertFalse(loaded.multimodal.enabled)
        XCTAssertEqual(loaded.multimodal.localeIdentifier, "zh-CN")
        XCTAssertFalse(loaded.multimodal.preferOnDeviceRecognition)
        XCTAssertFalse(loaded.multimodal.showAIpanelAfterRecognition)
    }
}
