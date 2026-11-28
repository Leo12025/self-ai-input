import XCTest
@testable import InputCore

final class ConfigManagerFeatureTests: XCTestCase {
    func testFeatureHelpersPersistToStore() async throws {
        let store = InMemoryConfigStore()
        let manager = ConfigManager(store: store)
        let provider = AIProvider(
            id: "p1",
            name: "主服务",
            endpointURL: "https://example.com/v1",
            model: "model-1"
        )

        _ = try await manager.updatePhrasePrefix("/")
        _ = try await manager.updateCustomVariables(["name": "小明"])
        _ = try await manager.updateScripts([InputScript(name: "脚本", trigger: "sc", steps: [.insert(text: "Hi")])])
        _ = try await manager.updateCloudDictionary(CloudDictionaryConfiguration(enabled: true))
        _ = try await manager.updateUserDictionary(UserDictionaryConfiguration(learningEnabled: false))
        _ = try await manager.updateGesture(hapticsEnabled: false, quickPathEnabled: false)
        _ = try await manager.updateAIProviders(activeProviderID: "p1", providers: [provider])
        _ = try await manager.updateRedaction(redactBeforeSend: false)
        _ = try await manager.updateSessionContext(sessionContextEnabled: false)
        _ = try await manager.updateTone(.detailed)

        let loaded = try await store.load()
        XCTAssertEqual(loaded.phrasePrefix, "/")
        XCTAssertEqual(loaded.customVariables["name"], "小明")
        XCTAssertEqual(loaded.scripts.count, 1)
        XCTAssertTrue(loaded.cloudDictionary.enabled)
        XCTAssertFalse(loaded.userDictionary.learningEnabled)
        XCTAssertFalse(loaded.gesture.hapticsEnabled)
        XCTAssertFalse(loaded.gesture.quickPathEnabled)
        XCTAssertEqual(loaded.ai.activeProviderID, "p1")
        XCTAssertEqual(loaded.ai.providers, [provider])
        XCTAssertFalse(loaded.privacy.redactBeforeSend)
        XCTAssertFalse(loaded.privacy.sessionContextEnabled)
        XCTAssertEqual(loaded.ai.tone, .detailed)
    }

    func testClearSessionContextResetsStore() async throws {
        let sessionStore = SessionContextStore()
        await sessionStore.remember(names: ["张三"], projects: ["项目A"])
        let manager = ConfigManager(store: InMemoryConfigStore(), sessionContextStore: sessionStore)

        _ = try await manager.clearSessionContext()

        let snapshot = await sessionStore.snapshot()
        XCTAssertTrue(snapshot.names.isEmpty)
        XCTAssertTrue(snapshot.projects.isEmpty)
    }
}
