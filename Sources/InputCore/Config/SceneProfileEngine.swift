import Foundation

public struct SceneProfileEngine: Sendable {
    public let profiles: [SceneProfile]
    public let fallback: SceneProfile

    public init(
        profiles: [SceneProfile] = InputConfiguration.defaultSceneProfiles,
        fallback: SceneProfile? = nil
    ) {
        self.profiles = profiles
        self.fallback = fallback ?? SceneProfile(id: "default", name: "默认", tone: .concise)
    }

    public func profile(for appIdentifier: String?) -> SceneProfile {
        guard let appIdentifier, !appIdentifier.isEmpty else { return fallback }

        for profile in profiles {
            for pattern in profile.appIdentifiers {
                if pattern.hasSuffix("*") {
                    let prefix = String(pattern.dropLast())
                    if appIdentifier.hasPrefix(prefix) { return profile }
                } else if appIdentifier == pattern {
                    return profile
                }
            }
        }
        return fallback
    }

    /// 基于宿主上下文文本匹配场景 profile：先按 id 命中（code/work/chat），再按名称命中
    /// （编程/工作/聊天），因此用户自定义 profile 只要复用这些 id 或名称即可生效。
    public func profile(forText text: String) -> SceneProfile {
        guard let scene = TextSceneDetector.detect(in: text) else { return fallback }

        if let matched = profiles.first(where: {
            $0.id.caseInsensitiveCompare(scene.rawValue) == .orderedSame
        }) {
            return matched
        }
        let displayName = Self.displayName(for: scene)
        if let matched = profiles.first(where: {
            $0.name.caseInsensitiveCompare(displayName) == .orderedSame
        }) {
            return matched
        }
        return fallback
    }

    private static func displayName(for scene: TextScene) -> String {
        switch scene {
        case .code: return "编程"
        case .work: return "工作"
        case .chat: return "聊天"
        }
    }

    /// 当前文本场景使用的短语组；空值视为默认组。
    public func phraseGroup(forText text: String) -> String {
        let group = profile(forText: text).phraseGroup
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return group.isEmpty ? "默认" : group
    }

    /// 当前文本场景允许的 AI 命令（带 `/` 前缀）；空数组表示不限制。
    public func allowedAICommands(forText text: String) -> [String] {
        profile(forText: text).aiCommands.compactMap { Self.normalizeCommand($0) }
    }

    /// 判断某条命令是否被当前文本场景允许。
    public func isAICommandAllowed(_ command: String, text: String) -> Bool {
        Self.isAICommandAllowed(command, allowedCommands: allowedAICommands(forText: text))
    }

    /// 当前场景使用的短语组；空值视为默认组。
    public func phraseGroup(for appIdentifier: String?) -> String {
        let group = profile(for: appIdentifier).phraseGroup
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return group.isEmpty ? "默认" : group
    }

    /// 当前场景允许的 AI 命令（带 `/` 前缀）；空数组表示不限制。
    public func allowedAICommands(for appIdentifier: String?) -> [String] {
        profile(for: appIdentifier).aiCommands.compactMap { Self.normalizeCommand($0) }
    }

    /// 判断某条命令是否被当前场景允许。命令可以是 `/写` 或 `写`。
    /// 允许列表为空时不限制；`/查` 可匹配 `/查资料` 这类带参数的命令。
    public func isAICommandAllowed(_ command: String, appIdentifier: String?) -> Bool {
        Self.isAICommandAllowed(command, allowedCommands: allowedAICommands(for: appIdentifier))
    }

    /// 显式允许列表版本，供没有场景上下文、但已拿到允许列表的调用方做兜底校验。
    public static func isAICommandAllowed(_ command: String, allowedCommands: [String]) -> Bool {
        guard !allowedCommands.isEmpty, let normalized = normalizeCommand(command) else { return true }
        return allowedCommands.contains { candidate in
            guard let allowed = normalizeCommand(candidate) else { return false }
            return normalized == allowed || normalized.hasPrefix(allowed + " ")
        }
    }

    private static func normalizeCommand(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let withSlash = trimmed.hasPrefix("/") ? trimmed : "/" + trimmed
        let token = String(withSlash.dropFirst())
            .split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? ""
        return token.isEmpty ? nil : "/" + token
    }

    /// 旧接口：对自带语气的命令（回复/续写/查资料）直接应用场景语气。
    public func apply(to command: AICommand, appIdentifier: String?) -> AICommand {
        applyingTone(profile(for: appIdentifier).tone, to: command)
    }

    /// 完整接口：所有支持的命令都应用语气；`.polish`/`.ask` 等无语气载荷的命令
    /// 通过返回的 `AIContext.tone` 传递，服务层用 `AICommand.prompt(with:)` 生成提示词。
    public func apply(
        to command: AICommand,
        context: AIContext,
        appIdentifier: String?
    ) -> (command: AICommand, context: AIContext) {
        var updatedContext = context
        updatedContext.tone = profile(for: appIdentifier).tone
        return (apply(to: command, appIdentifier: appIdentifier), updatedContext)
    }

    /// 基于文本场景应用语气，供无法读取宿主 bundle id 的键盘扩展使用。
    public func apply(
        to command: AICommand,
        context: AIContext,
        text: String
    ) -> (command: AICommand, context: AIContext) {
        let sceneProfile = profile(forText: text)
        var updatedContext = context
        updatedContext.tone = sceneProfile.tone
        return (applyingTone(sceneProfile.tone, to: command), updatedContext)
    }

    private func applyingTone(_ tone: Tone, to command: AICommand) -> AICommand {
        switch command {
        case .reply(let text, _):
            return .reply(text, tone: tone)
        case .continue(let text, _):
            return .continue(text, tone: tone)
        case .research(let text, _):
            return .research(text, tone: tone)
        default:
            return command
        }
    }
}
