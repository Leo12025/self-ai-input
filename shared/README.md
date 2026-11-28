# 双端共享资源

- App Group 标识为 `group.com.example.inputmethod`，定义在 `Sources/InputCore/Support/AppGroup.swift`，并与 iOS 容器 App、键盘扩展的 entitlements 保持一致。修改前需先在开发者后台注册新 App Group 并重新生成描述文件。
- 配置文件写入 App Group 容器下的 `input-config.json`，由 `FileConfigStore` 读写。macOS 无 App Group，改用 `~/Library/Application Support/InputMethodProduct/input-config.json`。
- API Key 不写入配置文件，存入 Keychain；iOS 使用 `$(AppIdentifierPrefix)com.leo12025.inputmethod.shared` 访问组在容器 App 与扩展间共享。
- 当前版本未实现 iCloud / CloudKit 同步；正式分发需付费开发者账号后再接入。
- 平台层源码（`macos/`、`ios/`）不参与 Swift Package 编译，需加入对应 Xcode target 后配置签名与权限。
