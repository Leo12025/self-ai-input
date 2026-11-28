import UIKit

/// 键盘整体布局模式。iPhone 上通过单手模式压缩，iPad 上支持悬浮/分体。
public enum KeyboardLayoutMode: String, CaseIterable, Sendable {
    case regular
    case oneHandedLeft
    case oneHandedRight
    case floating
    case split

    public var title: String {
        switch self {
        case .regular: return "标准"
        case .oneHandedLeft: return "单手·左"
        case .oneHandedRight: return "单手·右"
        case .floating: return "悬浮"
        case .split: return "分体"
        }
    }
}

/// 布局状态与小尺寸/大尺寸键盘的度量。所有数值由平台层使用，不写入共享配置。
public struct KeyboardLayoutState {
    public var mode: KeyboardLayoutMode = .regular
    public var scale: CGFloat = 1
    public var floatingOffset: CGPoint = .zero

    public init() {}

    public mutating func advanceMode() {
        let all = KeyboardLayoutMode.allCases
        guard let index = all.firstIndex(of: mode) else { return }
        mode = all[(index + 1) % all.count]
        if mode != .floating { floatingOffset = .zero }
    }

    public mutating func reset() {
        mode = .regular
        scale = 1
        floatingOffset = .zero
    }

    /// 紧凑键盘保持可读的小字号，常规（iPad）键盘放大到接近 32pt。
    public func keyFontSize(compact: Bool) -> CGFloat {
        compact ? 17 : 32
    }

    public func keyCornerRadius(compact: Bool) -> CGFloat {
        compact ? 6 : 10
    }

    public func rowSpacing(compact: Bool) -> CGFloat {
        compact ? 3 : 8
    }

    public func horizontalInset(width: CGFloat) -> CGFloat {
        switch mode {
        case .floating: return min(28, width * 0.08)
        case .split: return min(16, width * 0.04)
        case .regular, .oneHandedLeft, .oneHandedRight: return 4
        }
    }

    public func clampedScale(_ value: CGFloat) -> CGFloat {
        min(1.12, max(0.82, value))
    }

    /// 目标触摸区域：尽量达到 44pt，紧凑键盘按可用高度折中。
    public func touchTargetHeight(availableHeight: CGFloat) -> CGFloat {
        min(44, max(30, availableHeight))
    }
}
