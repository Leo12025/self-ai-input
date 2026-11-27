import AppKit

/// 菜单栏入口：权限引导、AI 开关、隐私模式。
public final class MenuBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var privacyModeEnabled = false

    public override init() {
        super.init()
        statusItem.button?.title = "输"
        let menu = NSMenu()

        menu.addItem(menuItem(title: "辅助功能权限：未授权", action: #selector(openAccessibilitySettings), tag: 1))
        menu.addItem(menuItem(title: "隐私模式", action: #selector(togglePrivacyMode), tag: 2))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(menuItem(title: "退出", action: #selector(quitApp), tag: 3))

        statusItem.menu = menu
        refreshPermissionState()
    }

    private func menuItem(title: String, action: Selector, tag: Int) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.tag = tag
        return item
    }

    public func setPrivacyMode(_ enabled: Bool) {
        privacyModeEnabled = enabled
        statusItem.button?.title = enabled ? "输·隐" : "输"
        statusItem.menu?.item(withTag: 2)?.state = enabled ? .on : .off
    }

    public func refreshPermissionState() {
        let trusted = HotkeyManager.isAccessibilityTrusted(prompt: false)
        let item = statusItem.menu?.item(withTag: 1)
        item?.title = trusted ? "辅助功能权限：已授权" : "开启辅助功能权限"
        item?.state = trusted ? .on : .off
    }

    @objc private func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshPermissionState()
        }
    }

    @objc private func togglePrivacyMode() {
        setPrivacyMode(!privacyModeEnabled)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
