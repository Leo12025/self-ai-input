import Foundation
import InputMethodKit
import InputCore

/// macOS 输入法会话的委托骨架。
/// 实际接入时将本类实例作为 IMKInputController 的 delegate。
public final class InputMethodDelegate: NSObject {
    private let phraseEngine = PhraseEngine()
    private var gestureMachine = GestureStateMachine()

    public override init() {
        super.init()
    }

    public func expand(_ buffer: String) -> ExpansionResult? {
        phraseEngine.expand(buffer)
    }

    public func handle(_ event: GestureEvent, elapsed: TimeInterval = 0) -> GestureAction {
        gestureMachine.handle(event, elapsed: elapsed)
    }
}
