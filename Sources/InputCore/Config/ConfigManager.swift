import Foundation

public actor ConfigManager {
    private let store: any ConfigStore
    private let sessionContextStore: SessionContextStore?
    private var cached: InputConfiguration?

    public init(store: any ConfigStore, sessionContextStore: SessionContextStore? = nil) {
        self.store = store
        self.sessionContextStore = sessionContextStore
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

    // MARK: - Feature helpers

    @discardableResult
    public func updatePhrasePrefix(_ prefix: String) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.phrasePrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await save(configuration)
    }

    @discardableResult
    public func updateCustomVariables(_ variables: [String: String]) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.customVariables = variables
        return try await save(configuration)
    }

    /// 替换全部场景配置；设置界面保存后负责广播 `ConfigDidChangeNotification`。
    @discardableResult
    public func updateSceneProfiles(_ profiles: [SceneProfile]) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.sceneProfiles = profiles
        return try await save(configuration)
    }

    @discardableResult
    public func updateScripts(_ scripts: [InputScript]) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.scripts = scripts
        return try await save(configuration)
    }

    @discardableResult
    public func updateCloudDictionary(
        _ configuration: CloudDictionaryConfiguration
    ) async throws -> InputConfiguration {
        var current = try await load()
        current.cloudDictionary = configuration
        return try await save(current)
    }

    @discardableResult
    public func updateUserDictionary(
        _ configuration: UserDictionaryConfiguration
    ) async throws -> InputConfiguration {
        var current = try await load()
        current.userDictionary = configuration
        return try await save(current)
    }

    @discardableResult
    public func updateGesture(
        longPressThreshold: TimeInterval? = nil,
        dynamicHotzoneEnabled: Bool? = nil,
        swipeDeleteEnabled: Bool? = nil,
        hapticsEnabled: Bool? = nil,
        keyPopupEnabled: Bool? = nil,
        quickPathEnabled: Bool? = nil
    ) async throws -> InputConfiguration {
        var configuration = try await load()
        if let longPressThreshold { configuration.gesture.longPressThreshold = longPressThreshold }
        if let dynamicHotzoneEnabled { configuration.gesture.dynamicHotzoneEnabled = dynamicHotzoneEnabled }
        if let swipeDeleteEnabled { configuration.gesture.swipeDeleteEnabled = swipeDeleteEnabled }
        if let hapticsEnabled { configuration.gesture.hapticsEnabled = hapticsEnabled }
        if let keyPopupEnabled { configuration.gesture.keyPopupEnabled = keyPopupEnabled }
        if let quickPathEnabled { configuration.gesture.quickPathEnabled = quickPathEnabled }
        return try await save(configuration)
    }

    @discardableResult
    public func updateAIProviders(
        activeProviderID: String?,
        providers: [AIProvider],
        researchEndpointURL: String? = nil,
        localFallbackEnabled: Bool? = nil
    ) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.ai.activeProviderID = activeProviderID
        configuration.ai.providers = providers
        if let researchEndpointURL { configuration.ai.researchEndpointURL = researchEndpointURL }
        if let localFallbackEnabled { configuration.ai.localFallbackEnabled = localFallbackEnabled }
        return try await save(configuration)
    }

    @discardableResult
    public func updateRedaction(redactBeforeSend: Bool) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.privacy.redactBeforeSend = redactBeforeSend
        return try await save(configuration)
    }

    @discardableResult
    public func updateSessionContext(sessionContextEnabled: Bool) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.privacy.sessionContextEnabled = sessionContextEnabled
        if !sessionContextEnabled { await sessionContextStore?.clear() }
        return try await save(configuration)
    }

    @discardableResult
    public func updateTone(_ tone: Tone) async throws -> InputConfiguration {
        var configuration = try await load()
        configuration.ai.tone = tone
        return try await save(configuration)
    }

    @discardableResult
    public func updateMultimodal(
        enabled: Bool? = nil,
        localeIdentifier: String?? = nil,
        preferOnDeviceRecognition: Bool? = nil,
        showAIpanelAfterRecognition: Bool? = nil
    ) async throws -> InputConfiguration {
        var configuration = try await load()
        if let enabled { configuration.multimodal.enabled = enabled }
        if let localeIdentifier { configuration.multimodal.localeIdentifier = localeIdentifier }
        if let preferOnDeviceRecognition {
            configuration.multimodal.preferOnDeviceRecognition = preferOnDeviceRecognition
        }
        if let showAIpanelAfterRecognition {
            configuration.multimodal.showAIpanelAfterRecognition = showAIpanelAfterRecognition
        }
        return try await save(configuration)
    }

    @discardableResult
    public func clearSessionContext() async throws -> InputConfiguration {
        await sessionContextStore?.clear()
        return try await load(forceRefresh: true)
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
