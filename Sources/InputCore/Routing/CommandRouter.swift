import Foundation

public enum InputRoute: Sendable, Equatable {
    case phrase(ExpansionResult)
    case ai(AICommand)
    case blocked(SensitiveCategory)
    case plain

    public var aiCommand: AICommand? {
        if case .ai(let command) = self { return command }
        return nil
    }
}

public struct CommandRouter: Sendable {
    private let phraseEngine: PhraseEngine
    private let privacyGuard: PrivacyGuard
    private let sceneEngine: SceneProfileEngine

    public init(
        phraseEngine: PhraseEngine = PhraseEngine(),
        privacyGuard: PrivacyGuard = PrivacyGuard(),
        sceneEngine: SceneProfileEngine? = nil
    ) {
        self.phraseEngine = phraseEngine
        self.privacyGuard = privacyGuard
        self.sceneEngine = sceneEngine ?? SceneProfileEngine(profiles: phraseEngine.configuration.sceneProfiles)
    }

    /// `appIdentifier` 为空时保持旧行为；传入时按场景配置限制可用的 AI 命令与短语组。
    public func route(
        _ text: String,
        fieldType: String? = nil,
        appIdentifier: String? = nil
    ) -> InputRoute {
        if let command = AICommandParser.parse(text),
           sceneEngine.isAICommandAllowed(text, appIdentifier: appIdentifier) {
            let decision = privacyGuard.canUseCloud(text: text, fieldType: fieldType)
            if !decision.allowed, let category = decision.blockedCategory {
                return .blocked(category)
            }
            return .ai(command)
        }

        if let expansion = phraseEngine.expand(text, appIdentifier: appIdentifier) {
            return .phrase(expansion)
        }
        return .plain
    }
}
