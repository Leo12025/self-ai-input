import SwiftUI
import InputCore

/// 容器 App 骨架：负责权限引导、设置与同步。
public struct ContainerApp: App {
    public init() {}

    public var body: some Scene {
        WindowGroup {
            ContainerRootView()
        }
    }
}

public struct ContainerRootView: View {
    @State private var configuration = InputConfiguration.default

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                Section("启用键盘") {
                    Text("设置 → 通用 → 键盘 → 键盘 → 添加新键盘")
                    Text("AI 与同步需要开启“允许完全访问”；不开启时自动进入本地模式。")
                }
                Section("快捷短语") {
                    Text("\(configuration.phrases.count) 条")
                }
            }
            .navigationTitle("输入法")
        }
    }
}
