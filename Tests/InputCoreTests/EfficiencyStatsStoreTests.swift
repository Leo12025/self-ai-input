import XCTest
@testable import InputCore

final class EfficiencyStatsStoreTests: XCTestCase {
    func testCommitAndPhraseStatisticsRoundTrip() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = EfficiencyStatsStore(directory: directory)
        await store.recordCommit(characterCount: 12, category: .plain)
        await store.recordCommit(characterCount: 5, category: .phrase, phraseKeyword: "addr")

        let snapshot = await store.snapshot()
        XCTAssertEqual(snapshot.commitCount, 2)
        XCTAssertEqual(snapshot.committedCharacters, 17)
        XCTAssertEqual(snapshot.phraseExpansions, 1)
        XCTAssertEqual(snapshot.rankedPhrases().first?.keyword, "addr")
        XCTAssertEqual(snapshot.rankedPhrases().first?.count, 1)

        let reloaded = EfficiencyStatsStore(directory: directory)
        let persisted = await reloaded.snapshot()
        XCTAssertEqual(persisted, snapshot)
    }

    func testSensitivePhraseIsCountedWithoutKeyword() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = EfficiencyStatsStore(directory: directory)
        await store.recordCommit(
            characterCount: 6,
            category: .phrase,
            phraseKeyword: "private-keyword",
            isSensitive: true
        )

        let snapshot = await store.snapshot()
        XCTAssertEqual(snapshot.phraseExpansions, 1)
        XCTAssertTrue(snapshot.topPhrases.isEmpty)
        XCTAssertFalse(snapshot.formattedReport().contains("private-keyword"))
    }

    func testAIUsageRecognitionAndBlockedCountsPersist() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = EfficiencyStatsStore(directory: directory)
        await store.recordAIUsage(
            command: "polish",
            estimatedSavedSeconds: 25,
            applied: true,
            usedFallback: false
        )
        await store.recordRecognition(source: .speech)
        await store.recordBlocked()

        let reloaded = EfficiencyStatsStore(directory: directory)
        let snapshot = await reloaded.snapshot()
        XCTAssertEqual(snapshot.aiCalls, 1)
        XCTAssertEqual(snapshot.aiInsertions, 1)
        XCTAssertEqual(snapshot.aiFallbackCalls, 0)
        XCTAssertEqual(snapshot.aiCommandCounts["polish"], 1)
        XCTAssertEqual(snapshot.estimatedSavedSeconds, 25)
        XCTAssertEqual(snapshot.recognitionCount, 1)
        XCTAssertEqual(snapshot.recognitionSourceCounts[RecognitionSource.speech.rawValue], 1)
        XCTAssertEqual(snapshot.blockedCount, 1)
        XCTAssertEqual(snapshot.todayUsage().aiCalls, 1)
    }

    func testPartialStatsFileFallsBackToDefaults() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: directory.appendingPathComponent(EfficiencyStatsStore.defaultFileName))

        let store = EfficiencyStatsStore(directory: directory)
        let snapshot = await store.snapshot()
        XCTAssertEqual(snapshot.schemaVersion, 1)
        XCTAssertEqual(snapshot.commitCount, 0)
        XCTAssertEqual(snapshot.typingCharactersPerMinute, 0)
    }

    func testClearResetsAllStatistics() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = EfficiencyStatsStore(directory: directory)
        await store.recordCommit(characterCount: 10, category: .plain)
        await store.recordAIUsage(command: "reply", estimatedSavedSeconds: 30)
        await store.clear()

        let reloaded = EfficiencyStatsStore(directory: directory)
        let snapshot = await reloaded.snapshot()
        XCTAssertEqual(snapshot.commitCount, 0)
        XCTAssertEqual(snapshot.aiCalls, 0)
        XCTAssertTrue(snapshot.dailyBuckets.isEmpty)
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
