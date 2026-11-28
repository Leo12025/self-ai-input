import Foundation

/// 小组件 / 快捷指令入口标识，后续映射到 InputCore 的 HotkeyAction。
public enum WidgetShortcut: String, Sendable {
    case askAI
    case privacyMode
    case openSettings
}

/// 容器 App 支持的设置页深链。该文件同时参与容器与 Widget 目标编译，
/// 因此这里只依赖 Foundation，便于两侧共用解析逻辑。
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

extension WidgetShortcut {
    /// 每个快捷入口使用不同的 action，便于容器侧分别路由。
    public var deepLinkURL: URL {
        URL(string: "inputmethod://settings?action=\(rawValue)")!
    }

    public var deepLinkSubtitle: String {
        switch self {
        case .askAI: return "打开 AI 与提供方设置"
        case .privacyMode: return "打开隐私与会话设置"
        case .openSettings: return "打开灵犀设置"
        }
    }
}
