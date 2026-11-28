import XCTest
@testable import InputCore

private final class AIProviderMockProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: NSError(domain: "AIProviderMock", code: 1))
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

final class AIFeatureTests: XCTestCase {
    func testParserRecognizesContinueAndResearchButKeepsShortLookupCommand() {
        XCTAssertEqual(AICommandParser.parse("/续写 故事"), .continue("故事"))
        XCTAssertEqual(AICommandParser.parse("/查资料 Swift"), .research("Swift"))
        XCTAssertEqual(AICommandParser.parse("/查 Swift"), .ask("Swift"))
    }

    func testRedactorMasksSensitiveIdentifiersOnly() {
        let text = "邮箱 a.b@example.com 手机 13800138000 身份证 110101199003071234 卡号 4111111111111111 短号 12345"
        let redacted = Redactor.redact(text)

        XCTAssertFalse(redacted.contains("a.b@example.com"))
        XCTAssertFalse(redacted.contains("13800138000"))
        XCTAssertFalse(redacted.contains("110101199003071234"))
        XCTAssertFalse(redacted.contains("4111111111111111"))
        XCTAssertEqual(redacted.components(separatedBy: "[已脱敏]").count - 1, 4)
        XCTAssertTrue(redacted.contains("短号 12345"))
    }

    func testSessionContextStoreRemembersDeduplicatesAndApplies() async {
        let store = SessionContextStore()
        await store.remember(names: ["张三", " 张三 ", "李四"], projects: ["项目A"])
        await store.remember(names: ["张三"], projects: ["项目A", "项目B"])

        let snapshot = await store.snapshot()
        XCTAssertEqual(snapshot.names, ["张三", "李四"])
        XCTAssertEqual(snapshot.projects, ["项目A", "项目B"])

        let prompt = await store.apply(to: "帮我写封邮件")
        XCTAssertTrue(prompt.hasPrefix("已知姓名："))
        XCTAssertTrue(prompt.contains("张三"))
        XCTAssertTrue(prompt.contains("项目B"))
        XCTAssertTrue(prompt.hasSuffix("帮我写封邮件"))

        await store.clear()
        let clearedPrompt = await store.apply(to: "帮我写封邮件")
        XCTAssertEqual(clearedPrompt, "帮我写封邮件")
    }

    func testLocalAIServiceSupportsAllCommandsDeterministically() async throws {
        let service = LocalAIService()
        let context = AIContext(text: "背景")
        let commands: [AICommand] = [
            .translate("你好"), .polish("你好"), .reply("收到", tone: .formal),
            .summarize("这是一段长文本，用于摘要"), .code("数组去重"), .ask("什么是Swift"),
            .continue("从前有座山"), .research("Swift 6 新特性")
        ]

        for command in commands {
            let first = try await service.run(command, context: context)
            let second = try await service.run(command, context: context)
            XCTAssertFalse(first.text.isEmpty)
            XCTAssertEqual(first.text, second.text)
        }
    }

    func testFactoryResolvesActiveProviderRoutesResearchAndFallsBackLocally() async throws {
        var capturedURLs: [URL] = []
        AIProviderMockProtocol.handler = { request in
            capturedURLs.append(request.url!)
            let body = #"{"choices":[{"message":{"role":"assistant","content":"ok"}}]}"#
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(body.utf8))
        }
        defer { AIProviderMockProtocol.handler = nil }

        let provider = AIProvider(
            id: "p1",
            name: "主服务",
            endpointURL: "https://primary.example/v1",
            model: "provider-model",
            apiKeyEnvironmentVariable: "PROVIDER_KEY"
        )
        var configuration = AIConfiguration()
        configuration.activeProviderID = "p1"
        configuration.providers = [provider]
        configuration.researchEndpointURL = "https://research.example/v1"

        let environment = ["PROVIDER_KEY": "secret"]
        XCTAssertTrue(AIServiceFactory.isConfigured(configuration: configuration, environment: environment))

        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [AIProviderMockProtocol.self]
        let service = AIServiceFactory.makeService(
            configuration: configuration,
            environment: environment,
            session: URLSession(configuration: sessionConfiguration)
        )

        _ = try await service.run(.translate("你好"), context: AIContext())
        _ = try await service.run(.research("Swift"), context: AIContext())

        XCTAssertEqual(capturedURLs.count, 2)
        XCTAssertTrue(capturedURLs[0].absoluteString.contains("primary.example"))
        XCTAssertTrue(capturedURLs[1].absoluteString.contains("research.example"))

        let fallback = AIServiceFactory.makeFallbackService(configuration: configuration)
        XCTAssertTrue(fallback is LocalAIService)
    }

    func testContextCarriesToneForAskAndPolishCommands() {
        let engine = SceneProfileEngine()
        let applied = engine.apply(
            to: .ask("明天天气"),
            context: AIContext(text: "明天天气"),
            appIdentifier: "com.apple.mail"
        )

        XCTAssertEqual(applied.context.tone, .formal)
        XCTAssertTrue(AICommand.ask("明天天气").prompt(with: applied.context).contains("formal"))
        XCTAssertTrue(AICommand.polish("这段话").prompt(with: applied.context).contains("formal"))

        let continued = engine.apply(
            to: .continue("故事"),
            context: AIContext(),
            appIdentifier: "com.apple.mail"
        )
        XCTAssertEqual(continued.command, .continue("故事", tone: .formal))
    }
}
