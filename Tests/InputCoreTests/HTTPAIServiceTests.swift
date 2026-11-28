import XCTest
@testable import InputCore

private final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: NSError(domain: "MockURLProtocol", code: 1))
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

final class HTTPAIServiceTests: XCTestCase {
    private struct CapturedRequest: Decodable {
        struct Message: Decodable {
            let role: String
            let content: String
        }

        let model: String
        let messages: [Message]
        let temperature: Double
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func requestBody(_ request: URLRequest?) -> Data? {
        if let body = request?.httpBody { return body }
        guard let stream = request?.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: bufferSize)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }

    private func makeEndpoint() -> AIEndpointConfiguration {
        AIEndpointConfiguration(
            url: URL(string: "https://example.com/v1/chat/completions")!,
            model: "test-model",
            apiKey: "test-key"
        )
    }

    func testSendsAuthorizationAndParsesResponse() async throws {
        var capturedRequest: URLRequest?
        MockURLProtocol.handler = { request in
            capturedRequest = request
            let body = """
            {"choices":[{"message":{"role":"assistant","content":"你好，这是 AI 回复"}}]}
            """
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(body.utf8))
        }
        defer { MockURLProtocol.handler = nil }

        let service = HTTPAIService(endpoint: makeEndpoint(), session: makeSession())
        let result = try await service.run(.translate("你好"), context: AIContext(text: "你好"))

        XCTAssertEqual(result.text, "你好，这是 AI 回复")
        XCTAssertEqual(capturedRequest?.value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
        XCTAssertEqual(capturedRequest?.httpMethod, "POST")

        let body = try XCTUnwrap(requestBody(capturedRequest))
        let decoded = try JSONDecoder().decode(CapturedRequest.self, from: body)
        XCTAssertEqual(decoded.model, "test-model")
        XCTAssertTrue(decoded.messages.contains { $0.content.contains("翻译成英文") })
    }

    func testThrowsOnHTTPError() async throws {
        MockURLProtocol.handler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 401,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }
        defer { MockURLProtocol.handler = nil }

        let service = HTTPAIService(endpoint: makeEndpoint(), session: makeSession())

        do {
            _ = try await service.run(.ask("你好"), context: AIContext())
            XCTFail("Expected HTTP error")
        } catch let error as AIServiceError {
            XCTAssertEqual(error, .httpStatus(401))
        }
    }

    func testFactoryFallsBackToMockWithoutEndpoint() async throws {
        let service = AIServiceFactory.makeService(
            configuration: AIConfiguration(),
            environment: [:]
        )
        let result = try await service.run(.ask("你好"), context: AIContext())

        XCTAssertEqual(result.text, "回答：你好")
    }

    func testFactoryUsesSecretStoreWhenEnvironmentIsEmpty() {
        var configuration = AIConfiguration()
        configuration.cloudEnabled = true
        configuration.endpointURL = "https://example.com/v1/chat/completions"
        configuration.model = "test-model"
        let secrets = InMemorySecretStore(["INPUT_METHOD_AI_API_KEY": "sk-test"])

        XCTAssertTrue(AIServiceFactory.isConfigured(
            configuration: configuration,
            environment: [:],
            secrets: secrets
        ))
        let service = AIServiceFactory.makeService(
            configuration: configuration,
            environment: [:],
            secrets: secrets
        )
        XCTAssertTrue(service is HTTPAIService)
    }
}
