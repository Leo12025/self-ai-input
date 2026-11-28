import Foundation

public struct AIEndpointConfiguration: Sendable {
    public let url: URL
    public let model: String
    public let apiKey: String

    public init(url: URL, model: String, apiKey: String) {
        self.url = url
        self.model = model
        self.apiKey = apiKey
    }
}

public enum AIServiceError: Error, LocalizedError, Equatable {
    case invalidResponse
    case httpStatus(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "AI 服务返回了无法解析的响应"
        case .httpStatus(let code):
            return "AI 服务返回 HTTP \(code)"
        }
    }
}

private struct ChatMessage: Codable, Sendable {
    let role: String
    let content: String
}

private struct ChatCompletionRequest: Codable, Sendable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double
}

private struct ChatCompletionResponse: Decodable, Sendable {
    let choices: [Choice]

    struct Choice: Decodable, Sendable {
        let message: ChatMessage
    }
}

public actor HTTPAIService: AICommandServicing {
    private let endpoint: AIEndpointConfiguration
    private let session: URLSession

    public init(endpoint: AIEndpointConfiguration, session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    public func run(_ command: AICommand, context: AIContext) async throws -> AIResult {
        var messages: [ChatMessage] = []
        if !context.text.isEmpty {
            messages.append(ChatMessage(role: "system", content: "当前输入内容：\(context.text)"))
        }
        if let selection = context.selection, !selection.isEmpty {
            messages.append(ChatMessage(role: "system", content: "用户选中的文本：\(selection)"))
        }
        messages.append(ChatMessage(role: "user", content: command.prompt(with: context)))

        let body = ChatCompletionRequest(
            model: endpoint.model,
            messages: messages,
            temperature: 0.4
        )

        var request = URLRequest(url: endpoint.url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(endpoint.apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIServiceError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw AIServiceError.httpStatus(httpResponse.statusCode)
        }

        let completion = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
        guard let content = completion.choices.first?.message.content else {
            throw AIServiceError.invalidResponse
        }

        let suggestions: [String]
        if case .reply = command {
            suggestions = Array(
                content
                    .split(separator: "\n")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .prefix(3)
            )
        } else {
            suggestions = []
        }
        return AIResult(text: content, suggestions: suggestions)
    }
}

/// `/查资料` 走独立研究端点时的内部路由服务。
private actor ResearchRoutingAIService: AICommandServicing {
    private let primary: any AICommandServicing
    private let research: any AICommandServicing

    init(primary: any AICommandServicing, research: any AICommandServicing) {
        self.primary = primary
        self.research = research
    }

    func run(_ command: AICommand, context: AIContext) async throws -> AIResult {
        if case .research = command {
            return try await research.run(command, context: context)
        }
        return try await primary.run(command, context: context)
    }
}

public enum AIServiceFactory {
    private struct ResolvedEndpoint {
        let urlString: String
        let model: String
        let account: String?
    }

    public static func isConfigured(
        configuration: AIConfiguration = AIConfiguration(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        secrets: (any SecretStoring)? = nil
    ) -> Bool {
        guard configuration.cloudEnabled else { return false }
        return [primaryEndpoint(configuration: configuration), researchEndpoint(configuration: configuration)]
            .compactMap { $0 }
            .contains { endpoint in
                resolvedAPIKey(account: endpoint.account, environment: environment, secrets: secrets) != nil
            }
    }

    public static func makeService(
        configuration: AIConfiguration = AIConfiguration(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        secrets: (any SecretStoring)? = nil
    ) -> any AICommandServicing {
        makeService(configuration: configuration, environment: environment, secrets: secrets, session: .shared)
    }

    /// 可注入 URLSession 的重载，便于平台层与测试替换网络栈。
    public static func makeService(
        configuration: AIConfiguration = AIConfiguration(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        secrets: (any SecretStoring)? = nil,
        session: URLSession
    ) -> any AICommandServicing {
        guard configuration.cloudEnabled else { return MockAIService() }

        func makeHTTP(_ resolved: ResolvedEndpoint?) -> HTTPAIService? {
            guard let resolved,
                  let url = URL(string: resolved.urlString),
                  let apiKey = resolvedAPIKey(account: resolved.account, environment: environment, secrets: secrets)
            else { return nil }
            return HTTPAIService(
                endpoint: AIEndpointConfiguration(url: url, model: resolved.model, apiKey: apiKey),
                session: session
            )
        }

        let primary = makeHTTP(primaryEndpoint(configuration: configuration))
        let research = makeHTTP(researchEndpoint(configuration: configuration))

        if let primary, let research {
            return ResearchRoutingAIService(primary: primary, research: research)
        }
        if let primary { return primary }
        if let research { return research }
        return MockAIService()
    }

    /// 云端失败后的确定性本地后备；关闭 localFallbackEnabled 时退回旧的 MockAIService。
    public static func makeFallbackService(
        configuration: AIConfiguration = AIConfiguration()
    ) -> any AICommandServicing {
        configuration.localFallbackEnabled ? LocalAIService() : MockAIService()
    }

    // MARK: - Endpoint resolution

    private static func primaryEndpoint(configuration: AIConfiguration) -> ResolvedEndpoint? {
        if let activeID = configuration.activeProviderID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !activeID.isEmpty,
           let provider = configuration.providers.first(where: { $0.id == activeID }),
           let urlString = provider.endpointURL?.trimmingCharacters(in: .whitespacesAndNewlines),
           !urlString.isEmpty {
            return ResolvedEndpoint(
                urlString: urlString,
                model: provider.model.isEmpty ? configuration.model : provider.model,
                account: provider.apiKeyEnvironmentVariable ?? configuration.apiKeyEnvironmentVariable
            )
        }

        guard let urlString = configuration.endpointURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !urlString.isEmpty else { return nil }
        return ResolvedEndpoint(
            urlString: urlString,
            model: configuration.model,
            account: configuration.apiKeyEnvironmentVariable
        )
    }

    private static func researchEndpoint(configuration: AIConfiguration) -> ResolvedEndpoint? {
        guard let urlString = configuration.researchEndpointURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !urlString.isEmpty else { return nil }
        let activeProvider = configuration.activeProviderID
            .flatMap { id in configuration.providers.first(where: { $0.id == id }) }
        let model = if let provider = activeProvider, !provider.model.isEmpty {
            provider.model
        } else {
            configuration.model
        }
        return ResolvedEndpoint(
            urlString: urlString,
            model: model,
            account: activeProvider?.apiKeyEnvironmentVariable ?? configuration.apiKeyEnvironmentVariable
        )
    }

    private static func resolvedAPIKey(
        account: String?,
        environment: [String: String],
        secrets: (any SecretStoring)?
    ) -> String? {
        let trimmed = account?.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyName = trimmed?.isEmpty == false ? trimmed! : "INPUT_METHOD_AI_API_KEY"
        if let stored = secrets?.secret(forAccount: keyName), !stored.isEmpty {
            return stored
        }
        if let environmentKey = environment[keyName], !environmentKey.isEmpty {
            return environmentKey
        }
        return nil
    }
}
