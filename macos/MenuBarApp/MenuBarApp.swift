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
            self?.menuController?.handle(action)
        }
        let controller = MenuBarController(hotkeyManager: hotkey, configManager: manager)

        self.configManager = manager
        self.hotkeyManager = hotkey
        self.menuController = controller
        hotkey.register()
    }
}
