import Foundation
import InputMethodKit
import InputCore

/// macOS 输入法会话的委托骨架。
/// 实际接入时将本类实例作为 IMKInputController 的 delegate。
public final class InputMethodDelegate: NSObject {
    private var composition = CompositionBuffer()
    private let hotzoneEngine = HotzoneEngine(layout: .macOSFloating)
    private var gestureMachine = GestureStateMachine()

    public override init() {
        super.init()
    }

    public func expand(_ buffer: String) -> ExpansionResult? {
        composition.clear()
        composition.append(buffer)
        return composition.commit()
    }

    public func handle(_ event: GestureEvent, elapsed: TimeInterval = 0) -> GestureAction {
        let action = gestureMachine.handle(event, elapsed: elapsed)
        _ = composition.handle(action)
        return action
    }

    /// 供浮动候选窗/面板调用：用归一化坐标命中热区并执行动作。
    public func handleHotzone(
        at point: Point,
        event: GestureEvent,
        elapsed: TimeInterval = 0
    ) -> GestureAction {
        guard let zone = hotzoneEngine.zone(at: point) else { return .none }
        let action = hotzoneEngine.action(
            for: zone,
            event: event,
            elapsed: elapsed,
            gesture: &gestureMachine
        )
        _ = composition.handle(action)
        return action
    }

    public func commitComposition() -> ExpansionResult? {
        composition.commit()
    }
}
