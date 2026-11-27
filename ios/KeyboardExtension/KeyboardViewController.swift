import UIKit
import InputCore

/// iOS 键盘扩展骨架：承载 Z0–Z5 热区与输入上屏。
public final class KeyboardViewController: UIInputViewController {
    private var composition = CompositionBuffer()
    private let hotzoneEngine = HotzoneEngine(layout: .iPhonePortrait)
    private var gestureMachine = GestureStateMachine()

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
    }

    /// 将视图坐标归一化为 0...1，再用 HotzoneEngine 命中区域并执行动作。
    public func handleTouch(at point: CGPoint, event: GestureEvent, elapsed: TimeInterval = 0) -> GestureAction? {
        guard view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        let normalized = Point(
            x: Double(point.x / view.bounds.width),
            y: Double(point.y / view.bounds.height)
        )
        guard let zone = hotzoneEngine.zone(at: normalized) else { return nil }

        let action = hotzoneEngine.action(
            for: zone,
            event: event,
            elapsed: elapsed,
            gesture: &gestureMachine
        )
        apply(action)
        return action
    }

    public func commitComposition() {
        guard let result = composition.commit() else { return }
        textDocumentProxy.insertText(result.text)
    }

    public func insertExpansion(for buffer: String) {
        composition.clear()
        composition.append(buffer)
        commitComposition()
    }

    public func handle(_ event: GestureEvent, elapsed: TimeInterval = 0) -> GestureAction {
        let action = gestureMachine.handle(event, elapsed: elapsed)
        apply(action)
        return action
    }

    private func apply(_ action: GestureAction) {
        if case .input(let string) = action, string == ". " {
            textDocumentProxy.insertText(string)
            return
        }
        if let result = composition.handle(action) {
            textDocumentProxy.insertText(result.text)
        }
    }
}
