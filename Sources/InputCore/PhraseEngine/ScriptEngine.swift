import Foundation

public enum ScriptActionHint: String, Codable, Sendable, Equatable {
    case insert
    case nextField
    case copy
    case clearContext
    case delay
}

public struct ScriptResult: Sendable, Equatable {
    public let text: String
    public let actionHints: [ScriptActionHint]

    public init(text: String, actionHints: [ScriptActionHint] = []) {
        self.text = text
        self.actionHints = actionHints
    }

    public var isNextField: Bool { actionHints.contains(.nextField) }
    public var isCopy: Bool { actionHints.contains(.copy) }
    public var isClearContext: Bool { actionHints.contains(.clearContext) }
}

public enum ScriptEngineError: Error, LocalizedError, Equatable {
    case invalidAICommand(String)

    public var errorDescription: String? {
        switch self {
        case .invalidAICommand(let command):
            return "脚本中的 AI 命令无法解析：\(command)"
        }
    }
}

/// 按顺序执行脚本步骤；不接触 UI 或剪贴板，只返回可供平台层执行的动作提示。
public struct ScriptEngine: Sendable {
    public let maximumDelayMilliseconds: Int

    public init(maximumDelayMilliseconds: Int = 1_000) {
        self.maximumDelayMilliseconds = min(1_000, max(0, maximumDelayMilliseconds))
    }

    public func run(
        _ script: InputScript,
        context: AIContext,
        aiService: any AICommandServicing
    ) async throws -> [ScriptResult] {
        var results: [ScriptResult] = []

        for step in script.steps {
            switch step {
            case .ai(let command):
                guard let parsed = AICommandParser.parse(command) else {
                    throw ScriptEngineError.invalidAICommand(command)
                }
                let result = try await aiService.run(parsed, context: context)
                results.append(ScriptResult(text: result.text))

            case .insert(let text):
                results.append(ScriptResult(text: text, actionHints: [.insert]))

            case .delay(let milliseconds):
                let capped = min(maximumDelayMilliseconds, max(0, milliseconds))
                if capped > 0 {
                    try await Task.sleep(nanoseconds: UInt64(capped) * 1_000_000)
                }

            case .nextField:
                results.append(ScriptResult(text: "", actionHints: [.nextField]))

            case .copy:
                results.append(ScriptResult(text: "", actionHints: [.copy]))

            case .clearContext:
                results.append(ScriptResult(text: "", actionHints: [.clearContext]))
            }
        }

        return results
    }
}
