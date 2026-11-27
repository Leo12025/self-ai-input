import SwiftUI

/// 容器 App 骨架：负责权限引导、设置与同步。
@main
public struct ContainerApp: App {
    public init() {}

    public var body: some Scene {
        WindowGroup {
            ContainerRootView()
        }
    }
}

public struct ContainerRootView: UIViewControllerRepresentable {
    public init() {}

    public func makeUIViewController(context: Context) -> ContainerSettingsViewController {
        ContainerSettingsViewController()
    }

    public func updateUIViewController(_ uiViewController: ContainerSettingsViewController, context: Context) {}
}
