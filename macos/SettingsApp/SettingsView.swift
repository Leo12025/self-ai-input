import SwiftUI

public struct SettingsView: View {
    private let configuration = InputConfiguration.default

    public init() {}

    public var body: some View {
        Form {
            Section("概览") {
                Text("快捷短语：\(configuration.phrases.count) 条")
                Text("热键绑定：\(configuration.hotkeys.count) 个")
                Text("动态热区：\(configuration.gesture.dynamicHotzoneEnabled ? "开启" : "关闭")")
                Text("云端 AI：\(configuration.ai.cloudEnabled ? "开启" : "关闭")")
            }
            Section("隐私") {
                Text("敏感字段保护：\(configuration.privacy.sensitiveFieldProtection ? "开启" : "关闭")")
            }
        }
        .frame(width: 420)
    }
}
