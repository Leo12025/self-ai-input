import Foundation

public struct ExpansionResult: Equatable, Sendable {
    public let text: String
    public let cursorOffset: Int?
    public let matchedKeyword: String

    public init(text: String, cursorOffset: Int?, matchedKeyword: String) {
        self.text = text
        self.cursorOffset = cursorOffset
        self.matchedKeyword = matchedKeyword
    }
}

public protocol VariableResolver: Sendable {
    func value(for name: String) -> String?
}

public struct DefaultVariableResolver: VariableResolver {
    public init() {}

    public func value(for name: String) -> String? {
        let formatter = DateFormatter()
        switch name {
        case "date":
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter.string(from: Date())
        case "time":
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: Date())
        default:
            return nil
        }
    }
}

public struct PhraseEngine: Sendable {
    public let configuration: InputConfiguration
    private let resolver: any VariableResolver

    public init(
        configuration: InputConfiguration = .default,
        resolver: any VariableResolver = DefaultVariableResolver()
    ) {
        self.configuration = configuration
        self.resolver = resolver
    }

    public func expand(_ buffer: String, hasDelimiter: Bool = false) -> ExpansionResult? {
        guard !buffer.isEmpty else { return nil }

        let matched = configuration.phrases
            .filter { $0.isEnabled && !$0.keyword.isEmpty && buffer.hasSuffix($0.keyword) }
            .max { $0.keyword.count < $1.keyword.count }

        guard let phrase = matched else { return nil }
        if phrase.expansionMode == .afterDelimiter && !hasDelimiter { return nil }

        let substituted = substituteVariables(in: phrase.expansion)
        var cursorOffset: Int?
        if let range = substituted.range(of: "{cursor}") {
            cursorOffset = substituted.distance(from: substituted.startIndex, to: range.lowerBound)
        }
        let finalText = substituted.replacingOccurrences(of: "{cursor}", with: "")
        return ExpansionResult(text: finalText, cursorOffset: cursorOffset, matchedKeyword: phrase.keyword)
    }

    private func substituteVariables(in text: String) -> String {
        var result = ""
        var index = text.startIndex

        while index < text.endIndex {
            if text[index] == "{", let end = text[index...].firstIndex(of: "}") {
                let name = String(text[text.index(after: index)..<end])
                if let value = resolver.value(for: name) {
                    result += value
                    index = text.index(after: end)
                    continue
                }
            }
            result.append(text[index])
            index = text.index(after: index)
        }
        return result
    }
}
