# 输入法工程（macOS + iOS）

按《输入法开发文档.md》第 6 章搭建的双端工程骨架。

## 结构

- `Sources/InputCore`：纯Swift共享内核（短语展开、输入缓冲区、手势状态机、几何热区引擎、AI 命令、隐私过滤、配置模型），不依赖 AppKit/UIKit。
- `Tests/InputCoreTests`：内核单元测试。
- `macos/`：macOS 输入法（InputMethodKit）、候选窗、菜单栏、全局热键、设置界面源码骨架。
- `ios/`：iOS 容器 App、键盘扩展、分享扩展、小组件源码骨架。
- `shared/`：双端共享资源与配置说明。

平台目录中的源码需要加入对应的 Xcode target 后参与编译；`InputCore` 可通过 Swift Package 独立编译测试。

## 本地验证

```bash
swift build --disable-sandbox
swift test --disable-sandbox
```

`--disable-sandbox` 用于关闭 SwiftPM 的嵌套沙盒；在部分 IDE 内置终端环境中，默认嵌套沙盒会被系统拒绝。

## 接入前需替换

- `Sources/InputCore/Support/AppGroup.swift` 中 `group.com.example.inputmethod` 改为实际 App Group 标识。
- `macos/`、`ios/` 目录中的骨架文件加入 Xcode 工程，并配置 InputMethodKit / Custom Keyboard Extension 的 Info.plist 与签名能力。
