import Foundation

/// 可配置的一个云端/本地 AI 提供方。
public struct AIProvider: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public var name: String
    public var endpointURL: String?
    public var model: String
    public var apiKeyEnvironmentVariable: String?

    public init(
        id: String = UUID().uuidString,
        name: String,
        endpointURL: String? = nil,
        model: String = "default",
        apiKeyEnvironmentVariable: String? = nil
    ) {
        self.id = id
        self.name = name
        self.endpointURL = endpointURL
        self.model = model
        self.apiKeyEnvironmentVariable = apiKeyEnvironmentVariable
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, endpointURL, model, apiKeyEnvironmentVariable
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        endpointURL = try container.decodeIfPresent(String.self, forKey: .endpointURL)
        model = try container.decodeIfPresent(String.self, forKey: .model) ?? "default"
        apiKeyEnvironmentVariable = try container.decodeIfPresent(String.self, forKey: .apiKeyEnvironmentVariable)
    }
}

public struct InputScript: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public var name: String
    public var trigger: String
    public var steps: [ScriptStep]
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        trigger: String,
        steps: [ScriptStep] = [],
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.trigger = trigger
        self.steps = steps
        self.isEnabled = isEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, trigger, steps, isEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        trigger = try container.decodeIfPresent(String.self, forKey: .trigger) ?? ""
        steps = try container.decodeIfPresent([ScriptStep].self, forKey: .steps) ?? []
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
    }
}

public enum ScriptStep: Codable, Sendable, Equatable {
    case ai(command: String)
    case insert(text: String)
    case delay(milliseconds: Int)
    case nextField
    case copy
    case clearContext

    private enum Keys: String, CodingKey {
        case type, command, text, milliseconds
    }

    private enum Kind: String, Codable {
        case ai, insert, delay, nextField, copy, clearContext
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        let kind = try container.decodeIfPresent(Kind.self, forKey: .type) ?? .insert
        switch kind {
        case .ai:
            self = .ai(command: try container.decodeIfPresent(String.self, forKey: .command) ?? "")
        case .insert:
            self = .insert(text: try container.decodeIfPresent(String.self, forKey: .text) ?? "")
        case .delay:
            self = .delay(milliseconds: try container.decodeIfPresent(Int.self, forKey: .milliseconds) ?? 0)
        case .nextField:
            self = .nextField
        case .copy:
            self = .copy
        case .clearContext:
            self = .clearContext
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        switch self {
        case .ai(let command):
            try container.encode(Kind.ai, forKey: .type)
            try container.encode(command, forKey: .command)
        case .insert(let text):
            try container.encode(Kind.insert, forKey: .type)
            try container.encode(text, forKey: .text)
        case .delay(let milliseconds):
            try container.encode(Kind.delay, forKey: .type)
            try container.encode(milliseconds, forKey: .milliseconds)
        case .nextField:
            try container.encode(Kind.nextField, forKey: .type)
        case .copy:
            try container.encode(Kind.copy, forKey: .type)
        case .clearContext:
            try container.encode(Kind.clearContext, forKey: .type)
        }
    }
}

public struct CloudDictionaryConfiguration: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var endpointURL: String?

    public init(enabled: Bool = false, endpointURL: String? = nil) {
        self.enabled = enabled
        self.endpointURL = endpointURL
    }

    public static let `default` = CloudDictionaryConfiguration()

    private enum CodingKeys: String, CodingKey {
        case enabled, endpointURL
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        endpointURL = try container.decodeIfPresent(String.self, forKey: .endpointURL)
    }
}

public struct UserDictionaryConfiguration: Codable, Sendable, Equatable {
    public var learningEnabled: Bool
    public var personalFrequencyEnabled: Bool
    public var cloudSyncEnabled: Bool

    public init(
        learningEnabled: Bool = true,
        personalFrequencyEnabled: Bool = true,
        cloudSyncEnabled: Bool = false
    ) {
        self.learningEnabled = learningEnabled
        self.personalFrequencyEnabled = personalFrequencyEnabled
        self.cloudSyncEnabled = cloudSyncEnabled
    }

    public static let `default` = UserDictionaryConfiguration()

    private enum CodingKeys: String, CodingKey {
        case learningEnabled, personalFrequencyEnabled, cloudSyncEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        learningEnabled = try container.decodeIfPresent(Bool.self, forKey: .learningEnabled) ?? true
        personalFrequencyEnabled = try container.decodeIfPresent(Bool.self, forKey: .personalFrequencyEnabled) ?? true
        cloudSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .cloudSyncEnabled) ?? false
    }
}

public enum PhraseImportFormat: String, Codable, Sendable, Equatable, CaseIterable {
    case sogou
    case rime
    case espanso
    case raycast
}

public enum AccessState: Sendable, Equatable {
    case granted
    case denied
    case unknown
}
