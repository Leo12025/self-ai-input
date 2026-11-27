import UIKit
import InputCore

/// iOS 键盘扩展骨架：承载 Z0–Z5 热区与输入上屏。
public final class KeyboardViewController: UIInputViewController {
    private let phraseEngine = PhraseEngine()
    private var gestureMachine = GestureStateMachine()

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
    }

    public func insertExpansion(for buffer: String) {
        guard let result = phraseEngine.expand(buffer) else { return }
        textDocumentProxy.insertText(result.text)
    }

    public func handle(_ event: GestureEvent, elapsed: TimeInterval = 0) -> GestureAction {
        gestureMachine.handle(event, elapsed: elapsed)
    }
}
