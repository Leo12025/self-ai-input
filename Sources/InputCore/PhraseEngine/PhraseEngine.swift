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
        formatter.locale = Locale(identifier: "en_US_POSIX")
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

        let prefix = configuration.phrasePrefix
        var best: (phrase: Phrase, length: Int, order: Int, isRegex: Bool)?
        for (order, phrase) in configuration.phrases.enumerated() {
            guard phrase.isEnabled else { continue }

            let length: Int?
            if phrase.isRegex {
                guard let regex = try? NSRegularExpression(pattern: phrase.keyword) else { continue }
                let subject: String
                if prefix.isEmpty {
                    subject = buffer
                } else if let range = buffer.range(of: prefix, options: .backwards) {
                    subject = String(buffer[range.upperBound...])
                } else {
                    continue
                }
                let matches = regex.matches(
                    in: subject,
                    range: NSRange(location: 0, length: (subject as NSString).length)
                )
                guard let last = matches.last, last.range.length > 0 else { continue }
                length = last.range.length
            } else {
                guard !phrase.keyword.isEmpty else { continue }
                let suffix = prefix + phrase.keyword
                guard buffer.hasSuffix(suffix) else { continue }
                length = phrase.keyword.count
            }

            guard let length else { continue }
            if let current = best {
                if length > current.length || (length == current.length && !phrase.isRegex && current.isRegex) {
                    best = (phrase, length, order, phrase.isRegex)
                }
            } else {
                best = (phrase, length, order, phrase.isRegex)
            }
        }

        guard let match = best else { return nil }
        let phrase = match.phrase
        if phrase.expansionMode == .afterDelimiter && !hasDelimiter { return nil }

        let substituted = substituteVariables(in: phrase.expansion)
        var finalText = substituted
        var cursorOffset: Int?
        for marker in ["${cursor}", "{cursor}"] {
            if let range = finalText.range(of: marker) {
                cursorOffset = finalText.distance(from: finalText.startIndex, to: range.lowerBound)
                finalText = finalText.replacingOccurrences(of: marker, with: "")
                break
            }
        }
        return ExpansionResult(text: finalText, cursorOffset: cursorOffset, matchedKeyword: phrase.keyword)
    }

    // MARK: - Variables

    private func substituteVariables(in text: String) -> String {
        var result = ""
        var index = text.startIndex

        while index < text.endIndex {
            let character = text[index]
            let openIndex: String.Index?
            if character == "{" {
                openIndex = index
            } else if character == "$",
                      text.index(after: index) < text.endIndex,
                      text[text.index(after: index)] == "{" {
                openIndex = text.index(after: index)
            } else {
                openIndex = nil
            }

            if let openIndex, let end = text[openIndex...].firstIndex(of: "}") {
                let name = String(text[text.index(after: openIndex)..<end])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let value = resolve(name) {
                    result += value
                    index = text.index(after: end)
                    continue
                }
            }
            result.append(character)
            index = text.index(after: index)
        }
        return result
    }

    private func resolve(_ name: String) -> String? {
        if let custom = configuration.customVariables[name] { return custom }
        if let resolved = resolver.value(for: name) { return resolved }
        switch name {
        case "date":
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter.string(from: Date())
        case "time":
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: Date())
        default:
            return nil
        }
    }
}
