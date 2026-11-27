import Foundation

public struct CompositionBuffer: Sendable {
    public private(set) var text: String
    private let phraseEngine: PhraseEngine

    public init(text: String = "", phraseEngine: PhraseEngine = PhraseEngine()) {
        self.text = text
        self.phraseEngine = phraseEngine
    }

    public mutating func append(_ string: String) {
        text.append(string)
    }

    public mutating func deleteBackward() {
        guard !text.isEmpty else { return }
        text.removeLast()
    }

    public mutating func clear() {
        text = ""
    }

    @discardableResult
    public mutating func commit() -> ExpansionResult? {
        guard let result = phraseEngine.expand(text) else { return nil }
        text = ""
        return result
    }

    @discardableResult
    public mutating func handle(delimiter: String) -> ExpansionResult? {
        if let result = phraseEngine.expand(text, hasDelimiter: true) {
            text = ""
            return result
        }
        append(delimiter)
        return nil
    }

    @discardableResult
    public mutating func handle(_ action: GestureAction) -> ExpansionResult? {
        switch action {
        case .input(let string):
            append(string)
            return nil
        case .deleteBackward:
            deleteBackward()
            return nil
        case .clearComposition:
            clear()
            return nil
        default:
            return nil
        }
    }
}
