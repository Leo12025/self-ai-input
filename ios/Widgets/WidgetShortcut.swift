import Foundation

/// 小组件 / 快捷指令入口标识，后续映射到 InputCore 的 HotkeyAction。
public enum WidgetShortcut: String, Sendable {
    case askAI
    case privacyMode
    case openSettings
}
