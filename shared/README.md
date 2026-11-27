# 双端共享资源

- App Group 标识在 `Sources/InputCore/Support/AppGroup.swift` 中定义，接入 Xcode 工程前需替换为实际 Team ID。
- 配置文件写入 App Group 容器下的 `input-config.json`，由 `FileConfigStore` 读写。
- iCloud / CloudKit 同步在容器 App 中启用，键盘扩展只有在用户开启“允许完全访问”后才可写共享容器。
- 平台层源码（`macos/`、`ios/`）不参与 Swift Package 编译，需加入对应 Xcode target 后配置签名与权限。
