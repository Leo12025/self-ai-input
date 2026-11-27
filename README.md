# 输入法工程（macOS + iOS）

按《输入法开发文档.md》第 6 章搭建的双端工程骨架。

## 结构

- `Sources/InputCore`：纯Swift共享内核（短语展开、输入缓冲区、手势状态机、几何热区与热键解析、AI 命令、命令路由、场景配置、隐私过滤、配置管理与持久化），不依赖 AppKit/UIKit。
- `Tests/InputCoreTests`：内核单元测试。
- `macos/`：macOS 输入法（InputMethodKit 事件链、组合文本、候选窗、上屏）、候选窗、菜单栏权限入口、CGEventTap 全局热键与屏幕边缘热区、可保存配置的设置界面。
- `ios/`：iOS 容器 App（App Group 配置持久化）、键盘扩展（按键视图、候选提示、长按变体、空格触控板、选区 AI）、分享扩展、小组件。
- `shared/`：双端共享资源与配置说明。

`InputMethodProduct.xcodeproj` 由 `scripts/generate_xcodeproj.py` 生成，包含 5 个 target：`InputMethod`（macOS 输入法 bundle）、`InputMethodSettings`（macOS 设置 App）、`InputMethodContainer`（iOS 容器 App）、`KeyboardExtension`、`ShareExtension`。Xcode 导航栏按 `Sources/Tests/macos/ios/shared` 的真实目录层级分组。各 target 直接编译 `InputCore` 源码，不依赖 SwiftPM 解析。`InputCore` 仍可通过 Swift Package 独立编译测试。

## 本地验证

Swift Package 单元测试：

```bash
swift build --disable-sandbox
swift test --disable-sandbox
```

Xcode 工程编译：

```bash
xcodebuild -project InputMethodProduct.xcodeproj -target InputMethodSettings -configuration Debug -destination 'generic/platform=macOS' build CODE_SIGNING_ALLOWED=NO
xcodebuild -project InputMethodProduct.xcodeproj -target InputMethod -configuration Debug -destination 'generic/platform=macOS' build CODE_SIGNING_ALLOWED=NO
xcodebuild -project InputMethodProduct.xcodeproj -target InputMethodContainer -configuration Debug -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
xcodebuild -project InputMethodProduct.xcodeproj -target KeyboardExtension -configuration Debug -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
xcodebuild -project InputMethodProduct.xcodeproj -target ShareExtension -configuration Debug -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```

若平台源码或 target 结构变化，重新生成工程：

```bash
python3 scripts/generate_xcodeproj.py
```

`--disable-sandbox` 用于关闭 SwiftPM 的嵌套沙盒；在部分 IDE 内置终端环境中，默认嵌套沙盒会被系统拒绝。

## AI 服务配置

`AIServiceFactory.makeService()` 在缺少配置时自动回退到 `MockAIService`。接入真实模型需设置 `AIConfiguration.endpointURL`（OpenAI 兼容 `/chat/completions`）与 `model`，并通过环境变量 `INPUT_METHOD_AI_API_KEY` 提供密钥；密钥不写入配置文件。未设置 endpoint 或密钥时，双端仍可编译运行，只是 AI 结果为本地模拟。

## 接入前需替换

- `Sources/InputCore/Support/AppGroup.swift` 与 `ios/*/*.entitlements` 中的 `group.com.example.inputmethod` 改为实际 App Group 标识。
- 真机/上架前配置 Development Team、签名与 App Group 能力；当前工程为本地无签名验证配置。
- 将 `InputMethod.bundle` 安装到 `~/Library/Input Methods/` 并在系统设置中添加输入源；当前仅验证到编译产物。
