import UIKit

/// 容器 App 入口：只负责提供 Scene 配置，界面与深链由 SceneDelegate 管理。
@main
public final class ContainerApp: UIResponder, UIApplicationDelegate {
    public func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: "Default Configuration",
            sessionRole: connectingSceneSession.role
        )
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// 容器 App 的窗口场景：设置、权限引导与 URL 快捷入口。
public final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    public var window: UIWindow?
    private var rootController: ContainerSettingsViewController?

    public func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let controller = ContainerSettingsViewController()
        rootController = controller

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UINavigationController(rootViewController: controller)
        window.makeKeyAndVisible()
        self.window = window

        for context in connectionOptions.urlContexts {
            apply(context.url)
        }
    }

    public func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts {
            apply(context.url)
        }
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
