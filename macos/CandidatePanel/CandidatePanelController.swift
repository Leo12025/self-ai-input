import AppKit
import InputCore

/// 候选窗骨架：可替换为 IMKCandidates 或自绘 NSPanel。
public final class CandidatePanelController: NSWindowController {
    private var candidates: [String] = []

    public func update(_ candidates: [String]) {
        self.candidates = candidates
    }

    public var currentCandidates: [String] {
        candidates
    }
}
