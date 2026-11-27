import SwiftUI
import InputCore

public struct SettingsView: View {
    @State private var configuration = InputConfiguration.default

    public init() {}

    public var body: some View {
        Form {
            Section("概览") {
                Text("快捷短语：\(configuration.phrases.count) 条")
                Text("热键绑定：\(configuration.hotkeys.count) 个")
                Toggle("动态热区", isOn: $configuration.gesture.dynamicHotzoneEnabled)
                Toggle("云端 AI", isOn: $configuration.ai.cloudEnabled)
            }
            Section("隐私") {
                Toggle("敏感字段保护", isOn: $configuration.privacy.sensitiveFieldProtection)
            }
        }
        .frame(width: 420)
    }
}
