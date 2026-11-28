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
        messages.append(ChatMessage(role: "user", content: command.prompt))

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

public enum AIServiceFactory {
    public static func isConfigured(
        configuration: AIConfiguration = AIConfiguration(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        secrets: (any SecretStoring)? = nil
    ) -> Bool {
        resolvedAPIKey(configuration: configuration, environment: environment, secrets: secrets) != nil
    }

    public static func makeService(
        configuration: AIConfiguration = AIConfiguration(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        secrets: (any SecretStoring)? = nil
    ) -> any AICommandServicing {
        guard configuration.cloudEnabled,
              let urlString = configuration.endpointURL, !urlString.isEmpty,
              let url = URL(string: urlString),
              let apiKey = resolvedAPIKey(
                configuration: configuration,
                environment: environment,
                secrets: secrets
              ) else {
            return MockAIService()
        }

        return HTTPAIService(
            endpoint: AIEndpointConfiguration(
                url: url,
                model: configuration.model,
                apiKey: apiKey
            )
        )
    }

    private static func resolvedAPIKey(
        configuration: AIConfiguration,
        environment: [String: String],
        secrets: (any SecretStoring)?
    ) -> String? {
        let account = configuration.apiKeyEnvironmentVariable?.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyName = account?.isEmpty == false ? account! : "INPUT_METHOD_AI_API_KEY"
        if let stored = secrets?.secret(forAccount: keyName), !stored.isEmpty {
            return stored
        }
        if let environmentKey = environment[keyName], !environmentKey.isEmpty {
            return environmentKey
        }
        return nil
    }
}
