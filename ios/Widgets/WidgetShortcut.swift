import Foundation

/// 小组件 / 快捷指令入口标识，后续映射到 InputCore 的 HotkeyAction。
public enum WidgetShortcut: String, Sendable {
    case askAI
    case privacyMode
    case openSettings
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
