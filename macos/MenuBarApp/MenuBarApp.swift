import AppKit
import SwiftUI

@main
struct InputMethodMenuBarApp: App {
    @NSApplicationDelegateAdaptor(MenuBarAppDelegate.self) private var delegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

final class MenuBarAppDelegate: NSObject, NSApplicationDelegate {
    private var configManager: ConfigManager?
    private var hotkeyManager: HotkeyManager?
    private var menuController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let manager = ConfigManager(
            store: FileConfigStore(directory: base.appendingPathComponent("InputMethodProduct", isDirectory: true))
        )
        let hotkey = HotkeyManager { [weak self] action in
            DispatchQueue.main.async {
                self?.menuController?.handle(action)
            }
        }
        let controller = MenuBarController(hotkeyManager: hotkey, configManager: manager)

        self.configManager = manager
        self.hotkeyManager = hotkey
        self.menuController = controller
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(configurationDidChange(_:)),
            name: ConfigDidChangeNotification.name,
            object: nil
        )
        // 保留原有权限提示：register() 内部以 prompt=true 调用 AXIsProcessTrustedWithOptions。
        hotkey.register()

        Task { [weak self] in
            guard let configuration = try? await manager.load(forceRefresh: true) else { return }
            DispatchQueue.main.async {
                guard let self else { return }
                self.hotkeyManager?.updateBindings(configuration.hotkeys)
                self.hotkeyManager?.setDynamicHotzoneEnabled(configuration.gesture.dynamicHotzoneEnabled)
            }
        }
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func configurationDidChange(_ notification: Notification) {
        guard let manager = configManager else { return }
        Task { [weak self] in
            guard let configuration = try? await manager.load(forceRefresh: true) else { return }
            DispatchQueue.main.async {
                guard let self else { return }
                self.hotkeyManager?.updateBindings(configuration.hotkeys)
                self.hotkeyManager?.setDynamicHotzoneEnabled(configuration.gesture.dynamicHotzoneEnabled)
            }
        }
    }
}
