import XCTest
@testable import InputCore

final class ConfigManagerTests: XCTestCase {
    func testUpdateAIPersistsToStore() async throws {
        let store = InMemoryConfigStore()
        let manager = ConfigManager(store: store)

        let updated = try await manager.updateAI(
            endpointURL: "  https://api.example.com/v1/chat/completions  ",
            model: "gpt-test",
            apiKeyEnvironmentVariable: "MY_KEY",
            cloudEnabled: false
        )

        XCTAssertEqual(updated.ai.endpointURL, "https://api.example.com/v1/chat/completions")
        XCTAssertEqual(updated.ai.model, "gpt-test")
        XCTAssertEqual(updated.ai.apiKeyEnvironmentVariable, "MY_KEY")
        XCTAssertFalse(updated.ai.cloudEnabled)

        let loaded = try await store.load()
        XCTAssertEqual(loaded.ai.model, "gpt-test")
    }

    func testExportImportRoundTrip() async throws {
        let store = InMemoryConfigStore()
        let manager = ConfigManager(store: store)
        var configuration = InputConfiguration()
        configuration.gesture.dynamicHotzoneEnabled = false

        _ = try await manager.save(configuration)
        let data = try await manager.exportJSON()

        let otherStore = InMemoryConfigStore()
        let otherManager = ConfigManager(store: otherStore)
        let imported = try await otherManager.importJSON(data)

        XCTAssertFalse(imported.gesture.dynamicHotzoneEnabled)
        XCTAssertEqual(imported.sceneProfiles.count, InputConfiguration.defaultSceneProfiles.count)
    }

    func testImportInvalidDataThrows() async throws {
        let manager = ConfigManager(store: InMemoryConfigStore())

        do {
            _ = try await manager.importJSON(Data("invalid".utf8))
            XCTFail("Expected import failure")
        } catch {
            XCTAssertNotNil(error)
        }
    }

    func testUpdateSceneProfilesPersistsToStore() async throws {
        let store = InMemoryConfigStore()
        let manager = ConfigManager(store: store)
        let profile = SceneProfile(id: "scene", name: "场景", appIdentifiers: ["com.example.*"])

        let updated = try await manager.updateSceneProfiles([profile])

        XCTAssertEqual(updated.sceneProfiles, [profile])
        let loaded = try await store.load()
        XCTAssertEqual(loaded.sceneProfiles, [profile])
    }
}
