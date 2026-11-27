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

    public init(
        phraseEngine: PhraseEngine = PhraseEngine(),
        privacyGuard: PrivacyGuard = PrivacyGuard()
    ) {
        self.phraseEngine = phraseEngine
        self.privacyGuard = privacyGuard
    }

    public func route(_ text: String, fieldType: String? = nil) -> InputRoute {
        if let command = AICommandParser.parse(text) {
            let decision = privacyGuard.canUseCloud(text: text, fieldType: fieldType)
            if !decision.allowed, let category = decision.blockedCategory {
                return .blocked(category)
            }
            return .ai(command)
        }

        if let expansion = phraseEngine.expand(text) {
            return .phrase(expansion)
        }
        return .plain
    }
}
