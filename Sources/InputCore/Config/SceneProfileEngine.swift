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

    public func apply(to command: AICommand, appIdentifier: String?) -> AICommand {
        let activeProfile = profile(for: appIdentifier)
        if case .reply(let text, _) = command {
            return .reply(text, tone: activeProfile.tone)
        }
        return command
    }
}
