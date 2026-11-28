import Foundation

public actor ConfigManager {
    private let store: any ConfigStore
    private var cached: InputConfiguration?

    public init(store: any ConfigStore) {
        self.store = store
    }

    @discardableResult
    public func load(forceRefresh: Bool = false) async throws -> InputConfiguration {
        if let cached, !forceRefresh { return cached }
        let configuration = try await store.load()
        cached = configuration
        return configuration
    }

    public func current() async -> InputConfiguration {
        if let cached { return cached }
        return (try? await load()) ?? InputConfiguration()
    }

    @discardableResult
    public func save(_ configuration: InputConfiguration) async throws -> InputConfiguration {
        try await store.save(configuration)
        cached = configuration
        return configuration
    }

    @discardableResult
    public func updateAI(
        endpointURL: String?,
        model: String,
        apiKeyEnvironmentVariable: String,
        cloudEnabled: Bool
    ) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.ai.endpointURL = endpointURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        configuration.ai.model = model
        configuration.ai.apiKeyEnvironmentVariable = apiKeyEnvironmentVariable
        configuration.ai.cloudEnabled = cloudEnabled
        return try await save(configuration)
    }

    @discardableResult
    public func updatePrivacy(privacyModeEnabled: Bool) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.privacy.privacyModeEnabled = privacyModeEnabled
        return try await save(configuration)
    }

    public func exportJSON() async throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(await load())
    }

    @discardableResult
    public func importJSON(_ data: Data) async throws -> InputConfiguration {
        let configuration = try JSONDecoder().decode(InputConfiguration.self, from: data)
        return try await save(configuration)
    }
}
