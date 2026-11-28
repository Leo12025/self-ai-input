import Foundation

/// 完全离线的确定性 AI 后备实现，不访问网络，也不依赖任何密钥。
public struct LocalAIService: AICommandServicing {
    public init() {}

    public func run(_ command: AICommand, context: AIContext) async throws -> AIResult {
        switch command {
        case .translate(let text):
            return AIResult(text: "离线译文：\(Self.source(text, context: context))")
        case .polish(let text, _):
            return AIResult(text: "\(Self.source(text, context: context))（已润色）\(Self.toneSuffix(context.tone))")
        case .reply(let text, let tone):
            let topic = Self.source(text, context: context)
            return AIResult(
                text: "离线回复：\(topic)",
                suggestions: tone == .empathetic
                    ? ["辛苦啦，我马上看", "理解你的情况，我来处理", "别急，我跟进一下"]
                    : ["好的，收到", "收到，我马上处理", "没问题，稍后同步"]
            )
        case .summarize(let text):
            let preview = Self.source(text, context: context).prefix(20)
            return AIResult(text: "离线摘要：\(preview)")
        case .code(let prompt):
            return AIResult(text: "// \(prompt)\nfunc generatedByLocalService() {}")
        case .ask(let question, _):
            return AIResult(text: "离线回答：\(Self.source(question, context: context))\(Self.toneSuffix(context.tone))")
        case .continue(let text, _):
            return AIResult(text: "续写（离线）：\(Self.source(text, context: context))……\(Self.toneSuffix(context.tone))")
        case .research(let text, _):
            let topic = Self.source(text, context: context)
            return AIResult(
                text: "资料要点（离线）：\n- \(topic)\n- 以上为本地生成内容，请联网核验最新信息\(Self.toneSuffix(context.tone))",
                suggestions: ["要点一", "要点二"]
            )
        }
    }

    private static func source(_ text: String, context: AIContext) -> String {
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return text }
        if let selection = context.selection, !selection.isEmpty { return selection }
        return context.text
    }

    private static func toneSuffix(_ tone: Tone?) -> String {
        guard let tone else { return "" }
        return "（语气：\(tone.rawValue)）"
    }
}
