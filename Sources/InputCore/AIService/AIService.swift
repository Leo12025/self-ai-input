import Foundation

public enum AICommand: Equatable, Sendable {
    case translate(String)
    case polish(String, tone: Tone? = nil)
    case reply(String, tone: Tone)
    case summarize(String)
    case code(String)
    case ask(String, tone: Tone? = nil)
    case `continue`(String, tone: Tone? = nil)
    case research(String, tone: Tone? = nil)

    public var prompt: String {
        switch self {
        case .translate(let text):
            return "将以下文本翻译成英文，只输出译文：\n\(text)"
        case .polish(let text, let tone):
            let base = "润色以下文本，保持原意，只输出润色结果：\n\(text)"
            return Self.withTone(base, tone: tone)
        case .reply(let text, let tone):
            return "根据以下语境生成 3 条回复，语气为 \(tone.rawValue)，每行一条：\n\(text)"
        case .summarize(let text):
            return "用中文总结以下内容，只输出摘要：\n\(text)"
        case .code(let text):
            return "根据需求生成简洁代码，只输出代码：\n\(text)"
        case .ask(let text, let tone):
            return Self.withTone(text, tone: tone)
        case .continue(let text, let tone):
            let base = "请续写以下文本，保持上下文和风格衔接，只输出续写内容：\n\(text)"
            return Self.withTone(base, tone: tone)
        case .research(let text, let tone):
            let base = "请查资料并整理要点回答以下问题，只输出要点：\n\(text)"
            return Self.withTone(base, tone: tone)
        }
    }

    /// 用于效率看板的稳定命令名，不包含任何提示词或输入正文。
    public var caseName: String {
        switch self {
        case .translate: return "translate"
        case .polish: return "polish"
        case .reply: return "reply"
        case .summarize: return "summarize"
        case .code: return "code"
        case .ask: return "ask"
        case .continue: return "continue"
        case .research: return "research"
        }
    }

    /// 按命令复杂度估算的手动输入耗时（秒），只用于本地效率统计。
    public var estimatedSavedSeconds: Double {
        switch self {
        case .translate: return 35
        case .polish: return 25
        case .reply: return 30
        case .summarize: return 45
        case .code: return 70
        case .ask: return 35
        case .continue: return 30
        case .research: return 70
        }
    }

    /// 场景语气作为前缀写入提示词；默认（nil）时保持旧提示词不变。
    private static func withTone(_ prompt: String, tone: Tone?) -> String {
        guard let tone else { return prompt }
        return "请以\(tone.rawValue)的语气回答。\n\(prompt)"
    }
}

public struct AIContext: Sendable {
    public var text: String
    public var selection: String?
    public var appIdentifier: String?
    /// 场景语气；由 `SceneProfileEngine.apply(to:context:appIdentifier:)` 写入。
    public var tone: Tone?

    public init(
        text: String = "",
        selection: String? = nil,
        appIdentifier: String? = nil,
        tone: Tone? = nil
    ) {
        self.text = text
        self.selection = selection
        self.appIdentifier = appIdentifier
        self.tone = tone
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

public extension AICommand {
    /// 优先使用场景上下文里的语气；没有场景语气时保持旧提示词。
    func prompt(with context: AIContext) -> String {
        guard let tone = context.tone else { return prompt }
        switch self {
        case .polish(let text, _):
            return AICommand.polish(text, tone: tone).prompt
        case .ask(let text, _):
            return AICommand.ask(text, tone: tone).prompt
        case .continue(let text, _):
            return AICommand.continue(text, tone: tone).prompt
        case .research(let text, _):
            return AICommand.research(text, tone: tone).prompt
        default:
            return prompt
        }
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
        case "查资料": return .research(argument)
        case "查": return .ask(argument)
        case "续写": return .continue(argument)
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
        case .polish(let text, _):
            let source = text.isEmpty ? context.text : text
            return AIResult(text: "\(source)（已润色）\(Self.toneSuffix(context.tone))")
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
        case .ask(let question, _):
            return AIResult(text: "回答：\(question)\(Self.toneSuffix(context.tone))")
        case .continue(let text, _):
            let source = text.isEmpty ? context.text : text
            return AIResult(text: "续写：\(source)（待续）\(Self.toneSuffix(context.tone))")
        case .research(let text, _):
            let source = text.isEmpty ? context.text : text
            return AIResult(
                text: "资料要点：\(source)\(Self.toneSuffix(context.tone))",
                suggestions: ["要点一", "要点二"]
            )
        }
    }

    private static func toneSuffix(_ tone: Tone?) -> String {
        guard let tone else { return "" }
        return "（语气：\(tone.rawValue)）"
    }
}
