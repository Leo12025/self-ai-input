import Foundation

/// 容器 App 支持的设置页深链。只依赖 Foundation，便于容器与 Widget 目标共用解析逻辑。
public struct SettingsDeepLink: Sendable, Equatable {
    public enum Action: Sendable, Equatable {
        case openSettings
        case askAI
        case privacyMode
        case script(id: String)
    }

    public let action: Action
    /// 每次解析生成新标识，确保重复打开同一链接也能触发一次路由。
    public let token: UUID

    public init(action: Action) {
        self.action = action
        self.token = UUID()
    }

    /// 解析 `inputmethod://settings?action=...`。
    /// 未知 action 会被当作脚本 id 处理，容器侧再决定是否存在对应脚本。
    public static func parse(_ url: URL) -> SettingsDeepLink? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "inputmethod" else { return nil }

        let host = components.host?.lowercased() ?? ""
        let path = components.path.lowercased()
        guard host == "settings" || path == "/settings" || path.isEmpty else { return nil }

        var rawAction: String?
        var explicitScriptID: String?
        for item in components.queryItems ?? [] {
            switch item.name.lowercased() {
            case "action":
                rawAction = item.value
            case "id", "scriptid":
                explicitScriptID = item.value
            default:
                break
            }
        }

        guard let raw = rawAction, !raw.isEmpty else {
            return SettingsDeepLink(action: .openSettings)
        }

        switch raw.lowercased() {
        case "open", "settings", "opensettings":
            return SettingsDeepLink(action: .openSettings)
        case "askai", "ai":
            return SettingsDeepLink(action: .askAI)
        case "privacy", "privacymode":
            return SettingsDeepLink(action: .privacyMode)
        case "script":
            let id = explicitScriptID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return id.isEmpty ? nil : SettingsDeepLink(action: .script(id: id))
        default:
            break
        }

        let lowered = raw.lowercased()
        var scriptID: String?
        if lowered.hasPrefix("script:") {
            scriptID = String(raw.dropFirst("script:".count))
        } else if lowered.hasPrefix("script=") {
            scriptID = String(raw.dropFirst("script=".count))
        } else {
            scriptID = raw
        }
        let trimmed = scriptID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return nil }
        return SettingsDeepLink(action: .script(id: trimmed))
    }
}
