import XCTest
@testable import InputCore

final class ConfigurationFeatureTests: XCTestCase {
    /// 老配置文件不含任何新增字段，必须能解码并拿到默认值。
    func testLegacyConfigurationJSONDecodesWithDefaults() throws {
        let legacy = """
        {
          "schemaVersion": 1,
          "phrases": [{"id":"p1","keyword":"yx","expansion":"已收到","group":"工作","isEnabled":true,"expansionMode":"immediate"}],
          "hotkeys": [],
          "gesture": {"longPressThreshold":0.5,"dynamicHotzoneEnabled":true,"swipeDeleteEnabled":true},
          "ai": {"provider":"mock","model":"default","tone":"concise","cloudEnabled":true,"endpointURL":null,"apiKeyEnvironmentVariable":"KEY"},
          "privacy": {"sensitiveFieldProtection":true,"blockedCategories":["password"],"clipboardProtection":true,"privacyModeEnabled":false},
          "sceneProfiles": []
        }
        """

        let configuration = try JSONDecoder().decode(InputConfiguration.self, from: Data(legacy.utf8))

        XCTAssertEqual(configuration.phrases.count, 1)
        XCTAssertFalse(configuration.phrases[0].isRegex)
        XCTAssertEqual(configuration.phrasePrefix, "")
        XCTAssertTrue(configuration.customVariables.isEmpty)
        XCTAssertTrue(configuration.scripts.isEmpty)
        XCTAssertEqual(configuration.cloudDictionary, .default)
        XCTAssertEqual(configuration.userDictionary, .default)
        XCTAssertTrue(configuration.ai.providers.isEmpty)
        XCTAssertNil(configuration.ai.activeProviderID)
        XCTAssertNil(configuration.ai.researchEndpointURL)
        XCTAssertTrue(configuration.ai.localFallbackEnabled)
        XCTAssertTrue(configuration.privacy.clipboardProtection)
        XCTAssertTrue(configuration.privacy.redactBeforeSend)
        XCTAssertTrue(configuration.privacy.sessionContextEnabled)
        XCTAssertTrue(configuration.gesture.hapticsEnabled)
        XCTAssertTrue(configuration.gesture.keyPopupEnabled)
        XCTAssertTrue(configuration.gesture.quickPathEnabled)
    }

    func testNewFieldsRoundTrip() throws {
        var configuration = InputConfiguration()
        configuration.phrasePrefix = "/"
        configuration.customVariables = ["name": "小明"]
        configuration.scripts = [InputScript(name: "日报", trigger: "rb", steps: [.insert(text: "完成")])]
        configuration.cloudDictionary = CloudDictionaryConfiguration(enabled: true, endpointURL: "https://example.com/dict")
        configuration.userDictionary = UserDictionaryConfiguration(learningEnabled: false, cloudSyncEnabled: true)
        configuration.ai.tone = .detailed
        configuration.ai.providers = [AIProvider(name: "主服务", endpointURL: "https://example.com/v1", model: "m1")]
        configuration.ai.activeProviderID = configuration.ai.providers[0].id
        configuration.ai.researchEndpointURL = "https://example.com/research"
        configuration.ai.localFallbackEnabled = false
        configuration.privacy.redactBeforeSend = false
        configuration.privacy.sessionContextEnabled = false
        configuration.gesture.hapticsEnabled = false
        configuration.gesture.keyPopupEnabled = false
        configuration.gesture.quickPathEnabled = false
        configuration.phrases[0].isRegex = true

        let data = try JSONEncoder().encode(configuration)
        let decoded = try JSONDecoder().decode(InputConfiguration.self, from: data)

        XCTAssertEqual(decoded, configuration)
    }
}
