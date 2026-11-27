import Foundation
import InputCore

/// 全局热键管理器骨架。
/// 实际接入时在此创建 CGEventTap，并在触发前检查“辅助功能”权限。
public final class HotkeyManager {
    public typealias Handler = (HotkeyAction) -> Void

    private let bindings: [HotkeyBinding]
    private let handler: Handler
    private let hotzoneEngine = HotzoneEngine(layout: .macOSFloating)
    private var eventTap: Any?

    public init(
        bindings: [HotkeyBinding] = InputConfiguration.default.hotkeys,
        handler: @escaping Handler
    ) {
        self.bindings = bindings
        self.handler = handler
    }

    public func register() {
        // TODO: 申请辅助功能权限并创建 CGEventTap
    }

    public func unregister() {
        eventTap = nil
    }

    public func action(for keyCombo: String) -> HotkeyAction? {
        bindings.first { $0.keyCombo == keyCombo }?.action
    }

    public func dispatch(_ keyCombo: String) {
        guard let action = action(for: keyCombo) else { return }
        handler(action)
    }

    /// 判断归一化坐标是否落在屏幕边缘热区，用于触发 AI 侧栏。
    public func shouldOpenAIPanel(at point: Point) -> Bool {
        guard let zone = hotzoneEngine.zone(at: point) else { return false }
        switch zone {
        case .screenEdgeLeft, .screenEdgeRight, .keyboardEdgeLeft, .keyboardEdgeRight:
            return true
        default:
            return false
        }
    }
}
