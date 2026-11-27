import UIKit
import InputCore

/// 分享扩展骨架：选中文本 → AI 命令。
public final class ShareViewController: UIViewController {
    private let aiService = MockAIService()

    public func handleSharedText(_ text: String) async {
        guard let command = AICommandParser.parse("/润色 \(text)") else { return }
        let result = try? await aiService.run(command, context: AIContext(text: text))
        _ = result
    }
}
