import UIKit

/// 容器 App 入口：负责配置设置、权限引导与 Widget/URL 快捷入口。
@main
public final class ContainerApp: UIResponder, UIApplicationDelegate {
    public var window: UIWindow?
    private var rootController: ContainerSettingsViewController?

    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let controller = ContainerSettingsViewController()
        rootController = controller

        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UINavigationController(rootViewController: controller)
        window.makeKeyAndVisible()
        self.window = window

        if let url = launchOptions?[.url] as? URL {
            apply(url)
        }
        return true
    }

    public func application(
        _ application: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        apply(url)
        return true
    }

    private func apply(_ url: URL) {
        let link = SettingsDeepLink.parse(url) ?? SettingsDeepLink(action: .openSettings)
        if let rootController {
            rootController.apply(deepLink: link)
        } else {
            pendingDeepLink = link
        }
    }

    private var pendingDeepLink: SettingsDeepLink? {
        didSet {
            guard let link = pendingDeepLink, let rootController else { return }
            rootController.apply(deepLink: link)
            pendingDeepLink = nil
        }
    }
}
