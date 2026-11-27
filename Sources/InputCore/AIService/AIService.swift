import Foundation

public enum AICommand: Equatable, Sendable {
    case translate(String)
    case polish(String)
    case reply(String, tone: Tone)
    case summarize(String)
    case code(String)
    case ask(String)

    public var prompt: String {
        switch self {
        case .translate(let text):
            return "将以下文本翻译成英文，只输出译文：\n\(text)"
        case .polish(let text):
            return "润色以下文本，保持原意，只输出润色结果：\n\(text)"
        case .reply(let text, let tone):
            return "根据以下语境生成 3 条回复，语气为 \(tone.rawValue)，每行一条：\n\(text)"
        case .summarize(let text):
            return "用中文总结以下内容，只输出摘要：\n\(text)"
        case .code(let text):
            return "根据需求生成简洁代码，只输出代码：\n\(text)"
        case .ask(let text):
            return text
        }
    }
}

public struct AIContext: Sendable {
    public var text: String
    public var selection: String?
    public var appIdentifier: String?

    public init(text: String = "", selection: String? = nil, appIdentifier: String? = nil) {
        self.text = text
        self.selection = selection
        self.appIdentifier = appIdentifier
    }
}

public struct AIResult: Sendable {
    public let text: String
    public let suggestions: [String]

    public init(text: String, suggestions: [String] = []) {
        self.text = text
        self.suggestions = suggestions
    }
}

public protocol AICommandServicing: Sendable {
    func run(_ command: AICommand, context: AIContext) async throws -> AIResult
}

public enum AICommandParser {
    public static func parse(_ input: String) -> AICommand? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("=") {
            return .ask(String(trimmed.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if trimmed.hasSuffix("=") {
            return .ask(String(trimmed.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        guard trimmed.hasPrefix("/") else { return nil }

        let body = String(trimmed.dropFirst())
        let parts = body.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
        let token = String(parts.first ?? "")
        let argument = parts.count > 1
            ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            : ""

        switch token {
        case "翻译": return .translate(argument)
        case "润色": return .polish(argument)
        case "写", "回复": return .reply(argument, tone: .concise)
        case "高情商": return .reply(argument, tone: .empathetic)
        case "查": return .ask(argument)
        case "码": return .code(argument)
        case "总结": return .summarize(argument)
        default: return .ask(body)
        }
    }
}

public actor MockAIService: AICommandServicing {
    public init() {}

    public func run(_ command: AICommand, context: AIContext) async throws -> AIResult {
        switch command {
        case .translate(let text):
            return AIResult(text: "翻译结果：\(text)")
        case .polish(let text):
            let source = text.isEmpty ? context.text : text
            return AIResult(text: "\(source)（已润色）")
        case .reply(let text, let tone):
            let topic = text.isEmpty ? context.text : text
            return AIResult(
                text: "回复：\(topic)",
                suggestions: tone == .empathetic
                    ? ["辛苦啦，我马上看", "理解你的情况，我来处理", "别急，我跟进一下"]
                    : ["好的，收到", "收到，我马上处理", "没问题，稍后同步"]
            )
        case .summarize(let text):
            let source = text.isEmpty ? context.text : text
            let preview = source.prefix(20)
            return AIResult(text: "摘要：\(preview)")
        case .code(let prompt):
            return AIResult(text: "// \(prompt)\nfunc generated() {}")
        case .ask(let question):
            return AIResult(text: "回答：\(question)")
        }
    }
}
