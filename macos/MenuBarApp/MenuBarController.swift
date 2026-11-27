import AppKit

/// 菜单栏入口：设置、AI 开关、隐私模式。
public final class MenuBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    public override init() {
        super.init()
        statusItem.button?.title = "输"
    }

    public func setPrivacyMode(_ enabled: Bool) {
        statusItem.button?.title = enabled ? "输·隐" : "输"
    }
}
