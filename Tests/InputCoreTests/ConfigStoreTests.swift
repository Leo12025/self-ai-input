import XCTest
@testable import InputCore

final class ConfigStoreTests: XCTestCase {
    func testInMemoryStoreRoundTrip() async throws {
        let store = InMemoryConfigStore()
        var configuration = InputConfiguration()
        configuration.ai.tone = .formal

        try await store.save(configuration)
        let loaded = try await store.load()

        XCTAssertEqual(loaded.ai.tone, .formal)
    }

    func testFileStoreRoundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FileConfigStore(directory: directory)
        var configuration = InputConfiguration()
        configuration.gesture.dynamicHotzoneEnabled = false

        try await store.save(configuration)
        let loaded = try await store.load()

        XCTAssertFalse(loaded.gesture.dynamicHotzoneEnabled)
        XCTAssertEqual(loaded.schemaVersion, 1)

        try? FileManager.default.removeItem(at: directory)
    }

    func testFileStorePersistsInputScheme() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FileConfigStore(directory: directory)
        var configuration = InputConfiguration()
        configuration.inputScheme = .wubi

        try await store.save(configuration)
        let loaded = try await store.load()

        XCTAssertEqual(loaded.inputScheme, .wubi)
        try? FileManager.default.removeItem(at: directory)
    }

    func testFileStoreReturnsDefaultWhenMissing() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FileConfigStore(directory: directory)

        let loaded = try await store.load()

        XCTAssertEqual(loaded.schemaVersion, InputConfiguration.default.schemaVersion)
    }

    func testConcurrentSavesOfDifferentFieldsAreMerged() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let firstStore = FileConfigStore(directory: directory)
        let secondStore = FileConfigStore(directory: directory)

        // 两个“进程”都基于同一份旧配置开始编辑，随后分别保存不同字段。
        let firstBase = try await firstStore.load()
        let secondBase = try await secondStore.load()

        var aiUpdate = firstBase
        aiUpdate.ai.tone = .formal
        try await firstStore.save(aiUpdate)

        var privacyUpdate = secondBase
        privacyUpdate.privacy.privacyModeEnabled = true
        try await secondStore.save(privacyUpdate)

        let merged = try await FileConfigStore(directory: directory).load()
        XCTAssertEqual(merged.ai.tone, .formal)
        XCTAssertTrue(merged.privacy.privacyModeEnabled)

        try? FileManager.default.removeItem(at: directory)
    }

    func testConfigDidChangeNotificationNameAndPost() throws {
        XCTAssertEqual(
            ConfigDidChangeNotification.name.rawValue,
            "com.leo12025.inputmethod.config.didChange"
        )
        let expectation = expectation(forNotification: ConfigDidChangeNotification.name, object: nil)
        ConfigDidChangeNotification.post()
        wait(for: [expectation], timeout: 1.0)
    }
}
