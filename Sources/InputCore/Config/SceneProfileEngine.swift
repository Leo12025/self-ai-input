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

    /// 旧接口：对自带语气的命令（回复/续写/查资料）直接应用场景语气。
    public func apply(to command: AICommand, appIdentifier: String?) -> AICommand {
        let tone = profile(for: appIdentifier).tone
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
}
