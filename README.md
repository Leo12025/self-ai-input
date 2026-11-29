# 灵犀输入法（Lingxi，macOS + iOS）

灵犀（Lingxi）是在《输入法开发文档.md》第 6 章工程骨架上继续完成的双端输入法：内置全拼词库与个人词库、上下文重排、短语/正则/脚本、手势热区、自绘候选与 AI 面板、语音/OCR 多模态输入、隐私脱敏、本地效率看板与本地/云端 AI 命令。

## 结构

- `Sources/InputCore`：纯 Swift 共享内核（拼音与个人词库、上下文重排、云词库客户端、短语/正则/变量/脚本与四格式导入、输入缓冲、手势状态机、几何热区与热键解析、AI 命令/多模型/会话上下文/脱敏/本地回退、命令路由、场景配置、隐私检测、本地效率统计、配置管理与持久化、Keychain 抽象），不依赖 AppKit/UIKit。
- `Tests/InputCoreTests`：内核单元测试（96 项）。
- `macos/`：macOS 输入法（InputMethodKit 事件链、组合文本、自绘候选面板、上屏）、菜单栏宿主 App（权限引导与降级、设置、AI 侧栏、选区工具条、语音听写与 OCR、效率看板、隐私模式、CGEventTap 全局热键与多屏边缘热区）、可保存配置的设置界面。
- `ios/`：iOS 容器 App（App Group 配置持久化、引导、URL 入口、短语/脚本/AI/手势设置、语音听写与 OCR、效率看板）、键盘扩展（候选条与完整候选浮层、AI 二级菜单、个人词库、快捷输入、长按变体、QuickPath、空格触控板、iPad 布局、选区 AI）、分享扩展（接收文本 → AI → 展示结果）、WidgetKit 小组件。
- `shared/`：双端共享资源与配置说明。

`InputMethodProduct.xcodeproj` 由 `scripts/generate_xcodeproj.py` 生成，包含 7 个 target：`InputMethod`（macOS 输入法 bundle）、`InputMethodSettings`、`MenuBarApp`（LSUIElement 菜单栏宿主）、`InputMethodContainer`、`KeyboardExtension`、`ShareExtension`、`WidgetExtension`。容器 App 的 `Embed App Extensions` 阶段会嵌入键盘、分享、小组件三个 `.appex`。各 target 直接编译 `InputCore` 源码，不依赖 SwiftPM 解析。

## 本地验证

Swift Package 单元测试：

```bash
swift build --disable-sandbox
swift test --disable-sandbox
```

Xcode 工程编译：

```bash
xcodebuild -project InputMethodProduct.xcodeproj -target InputMethodSettings -configuration Debug -destination 'generic/platform=macOS' build
xcodebuild -project InputMethodProduct.xcodeproj -target InputMethod -configuration Debug -destination 'generic/platform=macOS' build
xcodebuild -project InputMethodProduct.xcodeproj -target MenuBarApp -configuration Debug -destination 'generic/platform=macOS' build
xcodebuild -project InputMethodProduct.xcodeproj -scheme InputMethodContainer -configuration Debug -destination 'generic/platform=iOS Simulator' build
xcodebuild -project InputMethodProduct.xcodeproj -scheme KeyboardExtension -configuration Debug -destination 'generic/platform=iOS Simulator' build
xcodebuild -project InputMethodProduct.xcodeproj -scheme ShareExtension -configuration Debug -destination 'generic/platform=iOS Simulator' build
xcodebuild -project InputMethodProduct.xcodeproj -scheme WidgetExtension -configuration Debug -destination 'generic/platform=iOS Simulator' build
```

iOS 模拟器构建必须用 `-scheme`，用 `-target` 时 Xcode 会忽略 `-destination` 并按真机签名去找描述文件。模拟器容器 App 的产物在 `build/Debug-iphonesimulator/InputMethodContainer.app/PlugIns/`，包含 `KeyboardExtension.appex`、`ShareExtension.appex`、`WidgetExtension.appex`。

安装 macOS 输入法到用户目录：

```bash
scripts/install_input_method.sh
```

脚本会把 `InputMethod.bundle` 复制到 `~/Library/Input Methods/`，然后需在「系统设置 → 键盘 → 输入法」中添加输入源。菜单栏宿主 `MenuBarApp.app` 需单独启动，用于提供全局热键、权限引导和设置入口。

若平台源码或 target 结构变化，重新生成工程：

```bash
python3 scripts/generate_xcodeproj.py
```

## AI 服务配置

设置界面直接填写 API Key，密钥存入 Keychain（iOS 使用 App Identifier Prefix 共享的 `com.leo12025.inputmethod.shared` 访问组），不写入配置文件。配置中仍保留 `apiKeyEnvironmentVariable` 作为 Keychain 账户名，默认 `INPUT_METHOD_AI_API_KEY`；环境变量仅作为兼容回退。

- 设置页会显示「真实 AI 已就绪」或「当前为 Mock 模式」。
- `AIServiceFactory` 优先从 Keychain 读取密钥，其次读环境变量；都拿不到时回退 `MockAIService`。
- 勾选「敏感字段模式」后，AI 请求会被 `PrivacyGuard` 按密码字段拦截。

## 签名与 App ID

工程已开启签名（Automatic + Team `W9MA4VFH3F`，个人免费团队），Bundle ID 统一为 `com.leo12025.inputmethod.*`，配置集中在 `scripts/generate_xcodeproj.py` 顶部常量，改后需重新生成工程。

| Target | Bundle ID | 需要的 App ID |
| --- | --- | --- |
| InputMethod | `com.leo12025.inputmethod.ime` | 本地签名，无需注册 |
| InputMethodSettings | `com.leo12025.inputmethod.settings` | 本地签名，无需注册 |
| MenuBarApp | `com.leo12025.inputmethod.menubar` | 本地签名，无需注册 |
| InputMethodContainer | `com.leo12025.inputmethod.container` | 精确 App ID，已注册，开启 App Groups |
| KeyboardExtension | `com.leo12025.inputmethod.container.keyboard` | 精确 App ID，已注册，开启 App Groups |
| ShareExtension | `com.leo12025.inputmethod.container.share` | 精确 App ID，需首次在 Xcode 自动注册 |
| WidgetExtension | `com.leo12025.inputmethod.container.widget` | 精确 App ID，需首次在 Xcode 自动注册 |

- iOS 的 App Groups 不能用通配 App ID，容器 App 和键盘扩展必须各自保留精确 App ID。
- 分享扩展和小组件不使用 App Group，只声明 Keychain 访问组；首次真机构建时在 Xcode 的 Signing & Capabilities 中让 Xcode 自动注册 App ID。命令行因账号凭据无法代为更新 portal。
- 容器 App 嵌入三个扩展，因此真机构建需要这三个 App ID 全部就绪；免费团队配额释放前可用模拟器验证完整 App。
- App Group 标识沿用团队已注册的 `group.com.example.inputmethod`，与 `Sources/InputCore/Support/AppGroup.swift` 及容器/键盘的 entitlements 一致。若改名，必须先在开发者后台注册新 App Group 并重新生成描述文件。
- 个人免费团队的描述文件 7 天过期，不能上架/TestFlight；正式分发需付费开发者账号。

## 已知限制

- 内置 Rime `pinyin_simp` 词库（38,999 个拼音键、65,125 条候选），叠加用户词库、选择学习、个人稳定词频、上下文重排和可选云词库；词库来源与 Apache-2.0 许可声明写在 `Sources/InputCore/Pinyin/PinyinDictionaryData.swift` 文件头。
- 语音/OCR 结果默认先进入 AI 面板，不自动上屏。iOS 键盘扩展无麦克风权限，识别在容器 App 内完成，不能直接写入宿主输入框，需复制粘贴；macOS 屏幕选区 OCR 依赖屏幕录制权限。
- 效率看板只统计计数、类别和短触发词，不记录输入正文；macOS 写在共享 Application Support，iOS 写在 App Group 容器，键盘扩展需要完全访问才能跨进程共享统计。
- iOS 键盘扩展没有公开 API 获取宿主 App Bundle ID 或精确选区范围：场景检测使用文本上下文，选区替换按记录的源文本长度回删；键盘区外系统边缘手势和“跳到下一输入框”只能用 UIKit 可行行为近似替代。
- macOS 全局热键、屏幕边缘 AI 侧栏与选区工具条依赖辅助功能权限；被拒绝时通过菜单栏入口降级。不同宿主 App 对 IMK 事件转发程度不一致，保留 `IMKCandidates` 兼容路径。
- 四格式导入器覆盖常见写法，但无法保证所有厂商变体；本地 AI 回退是确定性规则引擎，不是训练模型。云词库与多模型需要用户提供端点。
- 当前版本没有 iCloud/CloudKit 同步；配置在设置保存、输入法激活、键盘出现时重新加载，没有文件监听或 IPC 强同步。真机 iOS 构建仍受免费团队 App ID/描述文件配额限制。
