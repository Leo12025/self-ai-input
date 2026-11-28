import XCTest
@testable import InputCore

private final class CloudDictionaryMockProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: NSError(domain: "CloudDictionaryMock", code: 1))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class PinyinPersonalizationTests: XCTestCase {
    func testUserDictionaryLearningPersistsAndRanksByFrequency() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = UserDictionaryStore(directory: directory)
        await store.recordSelection(pinyin: "nihao", candidate: "你好")
        await store.recordSelection(pinyin: "nihao", candidate: "你好")
        await store.recordSelection(pinyin: "nihao", candidate: "尼好")

        let learned = await store.candidates(for: "nihao")
        XCTAssertEqual(learned.first, "你好")
        let frequent = await store.personalFrequency(for: "nihao", candidate: "你好")
        let rare = await store.personalFrequency(for: "nihao", candidate: "尼好")
        XCTAssertGreaterThan(frequent, rare)

        let reloaded = UserDictionaryStore(directory: directory)
        let persisted = await reloaded.candidates(for: "nihao")
        XCTAssertEqual(persisted.first, "你好")

        await store.clear()
        let cleared = UserDictionaryStore(directory: directory)
        let afterClear = await cleared.candidates(for: "nihao")
        XCTAssertTrue(afterClear.isEmpty)
    }

    func testEngineReranksByPersonalFrequencyAndContextAndRespectsCap() async {
        let engine = PinyinEngine(
            dictionary: ["ni": ["你", "尼"], "hao": ["好"]],
            options: PinyinEngine.Options(maximumCandidates: 2)
        )
        XCTAssertEqual(engine.candidates(for: "nihao").first, "你好")

        let store = UserDictionaryStore(directory: nil, fileURL: nil)
        for _ in 0..<5 {
            await store.recordSelection(pinyin: "nihao", candidate: "尼好")
        }
        let frequencies = await store.frequencyMap(for: "nihao")
        let reranked = engine.candidates(
            for: "nihao",
            context: PinyinContext(),
            userDictionary: frequencies
        )
        XCTAssertEqual(reranked.first, "尼好")
        XCTAssertLessThanOrEqual(reranked.count, 2)

        let contextual = engine.candidates(
            for: "nihao",
            context: PinyinContext(precedingText: "我们正在讨论尼好项目", appIdentifier: nil),
            userDictionary: nil
        )
        XCTAssertEqual(contextual.first, "尼好")
    }

    func testCloudDictionaryClientParsesBothJSONShapesAndFailures() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CloudDictionaryMockProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = CloudDictionaryClient(endpointURL: "https://example.com/dict", session: session)

        func respond(_ body: String) {
            CloudDictionaryMockProtocol.handler = { request in
                let response = HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!
                return (response, Data(body.utf8))
            }
        }
        defer { CloudDictionaryMockProtocol.handler = nil }

        respond(#"{"candidates":["你好","您好"]}"#)
        let envelope = await client.candidates(for: "nihao")
        XCTAssertEqual(envelope, ["你好", "您好"])

        respond(#"["谢谢"]"#)
        let array = await client.candidates(for: "xiexie")
        XCTAssertEqual(array, ["谢谢"])

        CloudDictionaryMockProtocol.handler = { _ in
            throw NSError(domain: "CloudDictionaryMock", code: 42)
        }
        let failed = await client.candidates(for: "nihao")
        XCTAssertTrue(failed.isEmpty)
    }
}
