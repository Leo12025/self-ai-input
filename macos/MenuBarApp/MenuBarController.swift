import AppKit

/// 菜单栏入口：权限引导、设置、AI 开关、隐私模式。
public final class MenuBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let hotkeyManager: HotkeyManager
    private let configManager: ConfigManager
    private var privacyModeEnabled = false
    private var aiEnabled = true

    public init(hotkeyManager: HotkeyManager, configManager: ConfigManager) {
        self.hotkeyManager = hotkeyManager
        self.configManager = configManager
        super.init()
        statusItem.button?.title = "犀"

        let menu = NSMenu()
        menu.addItem(menuItem(title: "辅助功能权限：未授权", action: #selector(openAccessibilitySettings), tag: 1))
        menu.addItem(menuItem(title: "隐私模式", action: #selector(togglePrivacyMode), tag: 2))
        menu.addItem(menuItem(title: "设置…", action: #selector(openSettings), tag: 4))
        menu.addItem(menuItem(title: "云端 AI：开启", action: #selector(toggleAI), tag: 5))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(menuItem(title: "退出", action: #selector(quitApp), tag: 3))
        statusItem.menu = menu

        refreshPermissionState()
        loadConfiguration()
    }

    private func menuItem(title: String, action: Selector, tag: Int) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.tag = tag
        return item
    }

    public func setPrivacyMode(_ enabled: Bool) {
        privacyModeEnabled = enabled
        statusItem.button?.title = enabled ? "犀·隐" : "犀"
        statusItem.menu?.item(withTag: 2)?.state = enabled ? .on : .off
        Task { [weak self] in
            try? await self?.configManager.updatePrivacy(privacyModeEnabled: enabled)
        }
    }

    public func handle(_ action: HotkeyAction) {
        switch action {
        case .privacyMode:
            setPrivacyMode(!privacyModeEnabled)
        case .switchPersona:
            statusItem.button?.title = privacyModeEnabled ? "犀·隐" : "犀·备"
        case .askAI, .aiPanel, .voice:
            statusItem.button?.title = "犀·AI"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.statusItem.button?.title = self?.privacyModeEnabled == true ? "犀·隐" : "犀"
            }
        }
    }

    public func refreshPermissionState() {
        let trusted = HotkeyManager.isAccessibilityTrusted(prompt: false)
        let item = statusItem.menu?.item(withTag: 1)
        item?.title = trusted ? "辅助功能权限：已授权" : "开启辅助功能权限"
        item?.state = trusted ? .on : .off
        if trusted { hotkeyManager.register() }
    }

    private func loadConfiguration() {
        Task { [weak self] in
            guard let configuration = try? await self?.configManager.load(forceRefresh: true) else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.aiEnabled = configuration.ai.cloudEnabled
                self.statusItem.menu?.item(withTag: 5)?.title = self.aiEnabled ? "云端 AI：开启" : "云端 AI：关闭"
                self.setPrivacyMode(configuration.privacy.privacyModeEnabled)
            }
        }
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

    @objc private func openSettings() {
        let appURL = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .appendingPathComponent("InputMethodSettings.app")
        NSWorkspace.shared.open(appURL)
    }

    @objc private func toggleAI() {
        aiEnabled.toggle()
        statusItem.menu?.item(withTag: 5)?.title = aiEnabled ? "云端 AI：开启" : "云端 AI：关闭"
        Task { [weak self] in
            guard let self else { return }
            let configuration = try? await self.configManager.load()
            let ai = configuration?.ai ?? AIConfiguration()
            _ = try? await self.configManager.updateAI(
                endpointURL: ai.endpointURL,
                model: ai.model,
                apiKeyEnvironmentVariable: ai.apiKeyEnvironmentVariable ?? "INPUT_METHOD_AI_API_KEY",
                cloudEnabled: self.aiEnabled
            )
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
