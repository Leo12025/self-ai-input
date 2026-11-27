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

    func testFileStoreReturnsDefaultWhenMissing() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FileConfigStore(directory: directory)

        let loaded = try await store.load()

        XCTAssertEqual(loaded.schemaVersion, InputConfiguration.default.schemaVersion)
    }
}
