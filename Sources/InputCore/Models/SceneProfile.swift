import Foundation

public struct SceneProfile: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public var name: String
    public var appIdentifiers: [String]
    public var phraseGroup: String
    public var tone: Tone
    public var aiCommands: [String]

    public init(
        id: String = UUID().uuidString,
        name: String,
        appIdentifiers: [String] = [],
        phraseGroup: String = "默认",
        tone: Tone = .concise,
        aiCommands: [String] = []
    ) {
        self.id = id
        self.name = name
        self.appIdentifiers = appIdentifiers
        self.phraseGroup = phraseGroup
        self.tone = tone
        self.aiCommands = aiCommands
    }
}
