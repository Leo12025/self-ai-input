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

Xcode 工程编译（模拟器/本机已开启签名，无需再传 `CODE_SIGNING_ALLOWED=NO`）：

```bash
xcodebuild -project InputMethodProduct.xcodeproj -target InputMethodSettings -configuration Debug -destination 'generic/platform=macOS' build
xcodebuild -project InputMethodProduct.xcodeproj -target InputMethod -configuration Debug -destination 'generic/platform=macOS' build
xcodebuild -project InputMethodProduct.xcodeproj -scheme InputMethodContainer -configuration Debug -destination 'generic/platform=iOS Simulator' build
xcodebuild -project InputMethodProduct.xcodeproj -scheme KeyboardExtension -configuration Debug -destination 'generic/platform=iOS Simulator' build
xcodebuild -project InputMethodProduct.xcodeproj -scheme ShareExtension -configuration Debug -destination 'generic/platform=iOS Simulator' build
```

iOS 模拟器构建必须用 `-scheme`，用 `-target` 时 Xcode 会忽略 `-destination` 并按真机签名去找描述文件。

`InputMethodContainer` 已配置 Embed App Extensions，模拟器构建产物为 `build/Debug-iphonesimulator/InputMethodContainer.app/PlugIns/`，其中包含 `KeyboardExtension.appex` 和 `ShareExtension.appex`。`ios/Widgets/WidgetShortcut.swift` 已加入容器 target 编译。

若平台源码或 target 结构变化，重新生成工程：

```bash
python3 scripts/generate_xcodeproj.py
```

`--disable-sandbox` 用于关闭 SwiftPM 的嵌套沙盒；在部分 IDE 内置终端环境中，默认嵌套沙盒会被系统拒绝。

## AI 服务配置

`AIServiceFactory.makeService()` 在缺少配置时自动回退到 `MockAIService`。接入真实模型需设置 `AIConfiguration.endpointURL`（OpenAI 兼容 `/chat/completions`）与 `model`，并通过环境变量 `INPUT_METHOD_AI_API_KEY` 提供密钥；密钥不写入配置文件。未设置 endpoint 或密钥时，双端仍可编译运行，只是 AI 结果为本地模拟。

## 签名与 App ID

工程已开启签名（Automatic + Team `W9MA4VFH3F`，个人免费团队），Bundle ID 统一为 `com.leo12025.inputmethod.*`，配置集中在 `scripts/generate_xcodeproj.py` 顶部常量，改后需重新生成工程。

| Target | Bundle ID | 需要的 App ID |
| --- | --- | --- |
| InputMethod | `com.leo12025.inputmethod.ime` | 无需注册，本地签名 |
| InputMethodSettings | `com.leo12025.inputmethod.settings` | 无需注册，本地签名 |
| InputMethodContainer | `com.leo12025.inputmethod.container` | 精确 App ID，已注册，开启 App Groups |
| KeyboardExtension | `com.leo12025.inputmethod.container.keyboard` | 精确 App ID，已注册，开启 App Groups |
| ShareExtension | `com.leo12025.inputmethod.container.share` | 精确 App ID，需首次在 Xcode 自动注册 |

- iOS 的 App Groups 能力不能用通配 App ID，容器 App 和键盘扩展必须各自保留精确 App ID。分享扩展不使用 App Group，已移除其 entitlements 声明；它仍需要一个独立 App ID，首次真机构建时在 Xcode 的 Signing & Capabilities 中让 Xcode 自动注册即可（命令行因账号凭据缺失无法代为更新 portal）。
- App Group 标识沿用团队已注册的 `group.com.example.inputmethod`，与 `Sources/InputCore/Support/AppGroup.swift` 及容器/键盘的 entitlements 一致。若改名，必须先在开发者后台注册新 App Group 并重新生成描述文件。
- 容器 App 依赖并嵌入两个扩展，因此真机容器 App 的构建现在也需要分享扩展的 App ID 和描述文件；免费团队配额释放前，可用模拟器验证完整 App（包含两个扩展）。
- 个人免费团队的描述文件 7 天过期，不能上架/TestFlight；正式分发需付费开发者账号。
- 将 `InputMethod.bundle` 安装到 `~/Library/Input Methods/` 并在系统设置中添加输入源；当前仅验证到编译产物。
