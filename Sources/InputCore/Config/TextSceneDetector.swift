import Foundation

/// 基于宿主上下文文本的确定性场景识别结果。
public enum TextScene: String, Sendable {
    case code
    case work
    case chat
}

/// 纯本地文本场景检测：不读取宿主 bundle id、不联网、不依赖启发式模型。
///
/// 规则表（每条规则在整段文本中最多计一次分）：
/// - code 强规则 4 分：`func `、`class `、`struct `、`import `、`def `、`#include`、
///   `console.log`、`SELECT `（忽略大小写）；中规则 2 分：`let `、`var `、`{}`、`npm `、`git `、
///   `->`、`=>`；弱规则 1 分：`;`。
/// - work 强规则 4 分：`会议`、`邮件`、`方案`、`汇报`、`客户`、`项目`、`截止`、`deadline`、
///   `跟进`、`同步一下`；中规则 2 分：`收到，`、`请`；弱规则 1 分：`谢谢`。
/// - chat 强规则 4 分：`你好`、`在吗`、`哈哈`、`晚安`、`吗？`、`吗?`；
///   中规则 2 分：常见表情（😀😂🥰😍🤣😊😭👍🤔🎉❤ 等）。
/// 取总分最高者；同分按 code > work > chat 固定优先级；没有任何命中返回 nil。
public struct TextSceneDetector: Sendable {
    private struct Rule: Sendable {
        let term: String
        let weight: Int

        init(_ term: String, _ weight: Int) {
            self.term = term.lowercased()
            self.weight = weight
        }
    }

    private static let codeRules: [Rule] = [
        Rule("func ", 4),
        Rule("class ", 4),
        Rule("struct ", 4),
        Rule("import ", 4),
        Rule("def ", 4),
        Rule("#include", 4),
        Rule("console.log", 4),
        Rule("SELECT ", 4),
        Rule("let ", 2),
        Rule("var ", 2),
        Rule("{}", 2),
        Rule("npm ", 2),
        Rule("git ", 2),
        Rule("->", 2),
        Rule("=>", 2),
        Rule(";", 1)
    ]

    private static let workRules: [Rule] = [
        Rule("会议", 4),
        Rule("邮件", 4),
        Rule("方案", 4),
        Rule("汇报", 4),
        Rule("客户", 4),
        Rule("项目", 4),
        Rule("截止", 4),
        Rule("deadline", 4),
        Rule("跟进", 4),
        Rule("同步一下", 4),
        Rule("收到，", 2),
        Rule("请", 2),
        Rule("谢谢", 1)
    ]

    private static let chatRules: [Rule] = [
        Rule("你好", 4),
        Rule("在吗", 4),
        Rule("哈哈", 4),
        Rule("晚安", 4),
        Rule("吗？", 4),
        Rule("吗?", 4),
        Rule("😀", 2),
        Rule("😂", 2),
        Rule("😄", 2),
        Rule("😁", 2),
        Rule("😆", 2),
        Rule("😅", 2),
        Rule("😊", 2),
        Rule("😍", 2),
        Rule("🥰", 2),
        Rule("😘", 2),
        Rule("😜", 2),
        Rule("🤣", 2),
        Rule("🙂", 2),
        Rule("😉", 2),
        Rule("😎", 2),
        Rule("🥳", 2),
        Rule("😭", 2),
        Rule("🤔", 2),
        Rule("🤗", 2),
        Rule("😴", 2),
        Rule("👍", 2),
        Rule("👏", 2),
        Rule("🎉", 2),
        Rule("❤️", 2),
        Rule("❤", 2),
        Rule("💕", 2)
    ]

    private static let priority: [TextScene] = [.code, .work, .chat]

    public static func detect(in text: String) -> TextScene? {
        guard !text.isEmpty else { return nil }
        let lowered = text.lowercased()
        let scores: [TextScene: Int] = [
            .code: score(codeRules, in: lowered),
            .work: score(workRules, in: lowered),
            .chat: score(chatRules, in: lowered)
        ]

        var best: TextScene?
        var bestScore = 0
        for scene in priority {
            guard let candidate = scores[scene], candidate > bestScore else { continue }
            best = scene
            bestScore = candidate
        }
        return best
    }

    private static func score(_ rules: [Rule], in loweredText: String) -> Int {
        rules.reduce(0) { total, rule in
            total + (loweredText.contains(rule.term) ? rule.weight : 0)
        }
    }
}
