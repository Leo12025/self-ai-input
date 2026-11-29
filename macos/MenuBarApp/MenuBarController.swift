import AppKit
import Foundation

/// 菜单栏入口：权限引导、设置、AI 侧栏、隐私模式与辅助功能回退菜单。
public final class MenuBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var hotkeyManager: HotkeyManager
    private let configManager: ConfigManager
    private let executor = MenuBarAIExecutor()
    private let sidebar = AISidebarController.shared
    private let selectionToolbar = SelectionToolbarController.shared
    private let multimodal: MacOSMultimodalController

    private var privacyModeEnabled = false
    private var aiEnabled = true
    private var blockedCategory: SensitiveCategory?
    private var personaDetailed = false
    private var accessibilityTrusted = false

    public init(hotkeyManager: HotkeyManager, configManager: ConfigManager) {
        self.hotkeyManager = hotkeyManager
        self.configManager = configManager
        self.multimodal = MacOSMultimodalController(configManager: configManager)
        super.init()
        statusItem.button?.title = "犀"

        let menu = NSMenu()
        menu.addItem(menuItem(title: "辅助功能权限：未授权", action: #selector(openAccessibilitySettings), tag: 1))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(menuItem(title: "AI 侧栏", action: #selector(openAIPanel), tag: 6))
        menu.addItem(menuItem(title: "选中文本工具（润色/翻译/总结/回复/复制）",
                              action: #selector(openSelectionToolbar), tag: 7))
        menu.addItem(menuItem(title: "AI 提问（菜单回退）", action: #selector(askAIFromMenu), tag: 8))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(menuItem(title: "语音听写", action: #selector(startDictation), tag: 13))
        menu.addItem(menuItem(title: "停止听写", action: #selector(stopDictation), tag: 14))
        menu.addItem(menuItem(title: "OCR 剪贴板图片", action: #selector(ocrClipboardImage), tag: 15))
        menu.addItem(menuItem(title: "OCR 图片文件", action: #selector(ocrImageFile), tag: 16))
        menu.addItem(menuItem(title: "OCR 屏幕选区", action: #selector(ocrScreenSelection), tag: 17))
        menu.addItem(menuItem(title: "效率看板", action: #selector(openEfficiencyDashboard), tag: 18))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(menuItem(title: "隐私模式", action: #selector(togglePrivacyMode), tag: 2))
        menu.addItem(menuItem(title: "切换人设", action: #selector(switchPersona), tag: 9))
        menu.addItem(menuItem(title: "清除会话上下文", action: #selector(clearSessionContext), tag: 10))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(menuItem(title: "设置…", action: #selector(openSettings), tag: 4))
        menu.addItem(menuItem(title: "云端 AI：开启", action: #selector(toggleAI), tag: 5))

        let status = menuItem(title: "隐私状态：正常", action: nil, tag: 11)
        status.isEnabled = false
        menu.addItem(status)

        let limitation = menuItem(
            title: "辅助功能受限：全局热键/选中文本不可用，请使用本菜单",
            action: nil,
            tag: 12
        )
        limitation.isEnabled = false
        menu.addItem(limitation)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(menuItem(title: "退出", action: #selector(quitApp), tag: 3))
        statusItem.menu = menu

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(privacyBlocked(_:)),
            name: .macPrivacyBlocked,
            object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(privacyStatusCleared(_:)),
            name: .macPrivacyStatusCleared,
            object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(configurationDidChange(_:)),
            name: ConfigDidChangeNotification.name,
            object: nil
        )

        refreshPermissionState()
        loadConfiguration()
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    private func menuItem(title: String, action: Selector?, tag: Int) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = action == nil ? nil : self
        item.tag = tag
        return item
    }

    public func updateHotkeyManager(_ manager: HotkeyManager) {
        hotkeyManager = manager
        refreshPermissionState()
    }

    public func setPrivacyMode(_ enabled: Bool) {
        privacyModeEnabled = enabled
        updateStatusTitle()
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
            switchPersona()
        case .askAI:
            sidebar.open(query: "=请帮我处理当前内容")
        case .aiPanel:
            sidebar.open()
        case .voice:
            multimodal.startDictation()
        }
        updateStatusTitle()
    }

    public func refreshPermissionState() {
        let trusted = HotkeyManager.isAccessibilityTrusted(prompt: false)
        accessibilityTrusted = trusted
        statusItem.menu?.item(withTag: 1)?.title = trusted
            ? "辅助功能权限：已授权"
            : "开启辅助功能权限（当前受限）"
        statusItem.menu?.item(withTag: 1)?.state = trusted ? .on : .off
        statusItem.menu?.item(withTag: 12)?.title = trusted
            ? "辅助功能已授权：热键与选中文本可用"
            : "辅助功能受限：全局热键/选中文本不可用，请使用本菜单"
        if trusted {
            hotkeyManager.register()
        } else {
            hotkeyManager.unregister()
        }
        updateStatusTitle()
    }

    private func updateStatusTitle() {
        if let blockedCategory {
            statusItem.button?.title = "犀·阻"
            statusItem.menu?.item(withTag: 11)?.title =
                "隐私状态：已拦截 \(MenuBarAIExecutor.title(blockedCategory))"
        } else if privacyModeEnabled {
            statusItem.button?.title = "犀·隐"
            statusItem.menu?.item(withTag: 11)?.title = "隐私状态：隐私模式"
        } else if personaDetailed {
            statusItem.button?.title = "犀·详"
            statusItem.menu?.item(withTag: 11)?.title = "隐私状态：正常"
        } else {
            statusItem.button?.title = "犀"
            statusItem.menu?.item(withTag: 11)?.title = "隐私状态：正常"
        }
        _ = accessibilityTrusted
    }

    private func loadConfiguration() {
        Task { [weak self] in
            guard let self,
                  let configuration = try? await self.configManager.load(forceRefresh: true) else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.aiEnabled = configuration.ai.cloudEnabled
                self.statusItem.menu?.item(withTag: 5)?.title =
                    self.aiEnabled ? "云端 AI：开启" : "云端 AI：关闭"
                self.personaDetailed = configuration.ai.tone == .detailed
                self.hotkeyManager.setDynamicHotzoneEnabled(configuration.gesture.dynamicHotzoneEnabled)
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
        if privacyModeEnabled {
            AISidebarController.shared.close()
        }
    }

    @objc private func openSettings() {
        let appURL = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .appendingPathComponent("InputMethodSettings.app")
        NSWorkspace.shared.open(appURL)
    }

    @objc private func openEfficiencyDashboard() {
        Task { @MainActor in
            EfficiencyDashboardController.shared.show()
        }
    }

    @objc private func toggleAI() {
        aiEnabled.toggle()
        statusItem.menu?.item(withTag: 5)?.title = aiEnabled ? "云端 AI：开启" : "云端 AI：关闭"
        Task { [weak self] in
            guard let self else { return }
            let ai = await self.executor.configuration().ai
            _ = try? await self.configManager.updateAI(
                endpointURL: ai.endpointURL,
                model: ai.model,
                apiKeyEnvironmentVariable: ai.apiKeyEnvironmentVariable ?? "INPUT_METHOD_AI_API_KEY",
                cloudEnabled: self.aiEnabled
            )
        }
    }

    @objc private func openAIPanel() {
        sidebar.open()
    }

    @objc private func openSelectionToolbar() {
        if !accessibilityTrusted {
            refreshPermissionState()
        }
        selectionToolbar.show()
    }

    @objc private func askAIFromMenu() {
        sidebar.open(query: "=请帮我处理当前内容")
    }

    @objc private func startDictation() {
        multimodal.startDictation()
    }

    @objc private func stopDictation() {
        multimodal.stopDictation()
    }

    @objc private func ocrClipboardImage() {
        multimodal.recognizeClipboardImage()
    }

    @objc private func ocrImageFile() {
        multimodal.chooseImageFile()
    }

    @objc private func ocrScreenSelection() {
        multimodal.captureScreenSelection()
    }

    @objc private func switchPersona() {
        personaDetailed.toggle()
        updateStatusTitle()
        Task { [weak self] in
            guard let self else { return }
            _ = try? await self.configManager.updateTone(self.personaDetailed ? .detailed : .concise)
            DistributedNotificationCenter.default().postNotificationName(
                .macPersonaChanged,
                object: nil,
                userInfo: ["detailed": self.personaDetailed],
                deliverImmediately: true
            )
        }
    }

    @objc private func clearSessionContext() {
        Task { [weak self] in
            guard let self else { return }
            await self.executor.clearSessionContext()
            DistributedNotificationCenter.default().postNotificationName(
                .macPrivacyStatusCleared,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            DispatchQueue.main.async {
                self.statusItem.menu?.item(withTag: 10)?.title = "清除会话上下文（已完成）"
            }
        }
    }

    @objc private func privacyBlocked(_ notification: Notification) {
        let raw = notification.userInfo?["category"] as? String
        blockedCategory = raw.flatMap(SensitiveCategory.init(rawValue:)) ?? .password
        updateStatusTitle()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            guard let self, self.blockedCategory?.rawValue == raw else { return }
            self.blockedCategory = nil
            self.updateStatusTitle()
        }
    }

    @objc private func privacyStatusCleared(_ notification: Notification) {
        blockedCategory = nil
        updateStatusTitle()
    }

    @objc private func configurationDidChange(_ notification: Notification) {
        loadConfiguration()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
