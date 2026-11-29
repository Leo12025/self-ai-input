import AppKit
import Foundation

public protocol CandidateAIPanelDelegate: AnyObject {
    func candidateAIPanel(_ panel: CandidateAIPanelController, apply text: String, replaceSelection: Bool)
    func candidateAIPanel(_ panel: CandidateAIPanelController, copy text: String)
    func candidateAIPanelDidCancel(_ panel: CandidateAIPanelController)
}

/// 候选面板旁的 AI 区域。只在用户显式点击 AI/次级操作或输入 AI 命令时显示。
public final class CandidateAIPanelController: NSWindowController {
    public weak var delegate: CandidateAIPanelDelegate?
    /// 由宿主注入 AI 执行器，避免本类直接读取配置或访问网络。
    var executor: ((AICommand, AIContext) async -> MacAIOutcome)?

    private let queryField = NSTextField(string: "")
    private let sourceLabel = NSTextField(labelWithString: "")
    private let resultView = AIResultTextView()
    private let statusLabel = NSTextField(labelWithString: "")
    private var sourceText = ""
    private var allowedAICommands: [String] = []
    private var lastCommand: AICommand?
    private var lastContext = AIContext()
    private var isBusy = false

    public init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 380),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "AI 助手"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        super.init(window: panel)
        panel.contentView = buildContentView()
        resultView.aiDelegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 展示前同步当前场景允许的 AI 命令；空数组表示不限制。
    func configure(allowedAICommands: [String]) {
        self.allowedAICommands = allowedAICommands
        updatePlaceholder()
    }

    func show(query: String? = nil, source: String, allowedAICommands: [String]? = nil) {
        if let allowedAICommands { configure(allowedAICommands: allowedAICommands) }
        sourceText = source
        queryField.stringValue = query ?? ""
        sourceLabel.stringValue = "上下文：\(source.isEmpty ? "（无）" : String(source.prefix(80)))"
        resultView.string = ""
        statusLabel.stringValue = "输入指令后点击“运行”；Esc 关闭，Tab 进入编辑态"
        window?.setFrameOrigin(Self.defaultOrigin())
        window?.orderFront(nil)
        if let query, !query.isEmpty { runQuery() }
    }

    public func present(result: AIResult, status: String? = nil) {
        resultView.string = result.text
        if let suggestion = result.suggestions.first, result.text.isEmpty {
            resultView.string = suggestion
        }
        statusLabel.stringValue = status ?? "可插入、替换或复制；Tab 编辑态 / Esc 取消"
    }

    public func presentStatus(_ text: String) {
        statusLabel.stringValue = text
    }

    public func hide() {
        window?.orderOut(nil)
        isBusy = false
    }

    public var isVisible: Bool { window?.isVisible == true }

    private func buildContentView() -> NSView {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 480, height: 380))
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        updatePlaceholder()
        queryField.font = .systemFont(ofSize: 13)
        sourceLabel.font = .systemFont(ofSize: 11)
        sourceLabel.textColor = .secondaryLabelColor
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.documentView = resultView
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 170).isActive = true
        resultView.isEditable = false
        resultView.isSelectable = true
        resultView.font = .systemFont(ofSize: 13)
        resultView.textColor = .labelColor

        stack.addArrangedSubview(inputRow(title: "指令", field: queryField, buttonTitle: "运行", action: #selector(runQuery)))
        stack.addArrangedSubview(sourceLabel)
        stack.addArrangedSubview(scroll)
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(actionRow())

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
            queryField.widthAnchor.constraint(equalToConstant: 360)
        ])
        return container
    }

    private func inputRow(title: String, field: NSTextField, buttonTitle: String, action: Selector) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        let label = NSTextField(labelWithString: title)
        label.widthAnchor.constraint(equalToConstant: 44).isActive = true
        let button = NSButton(title: buttonTitle, target: self, action: action)
        button.bezelStyle = .rounded
        row.addArrangedSubview(label)
        row.addArrangedSubview(field)
        row.addArrangedSubview(button)
        return row
    }

    private func actionRow() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 6
        for item in [
            ("插入", #selector(insertResult)),
            ("替换", #selector(replaceResult)),
            ("复制", #selector(copyResult)),
            ("重新生成", #selector(regenerateResult)),
            ("Tab 编辑态", #selector(toggleEditMode)),
            ("Esc 取消", #selector(cancel))
        ] {
            let button = NSButton(title: item.0, target: self, action: item.1)
            button.bezelStyle = .rounded
            button.font = .systemFont(ofSize: 11)
            row.addArrangedSubview(button)
        }
        return row
    }

    private static func defaultOrigin() -> CGPoint {
        guard let frame = NSScreen.main?.visibleFrame else { return .zero }
        return CGPoint(x: frame.midX - 240, y: frame.midY - 190)
    }

    private func updatePlaceholder() {
        if allowedAICommands.isEmpty {
            queryField.placeholderString = "不限制命令，例如：/润色、/翻译、= 自定义问题"
        } else {
            queryField.placeholderString = "可用命令：\(allowedAICommands.joined(separator: "、"))；= 自定义问题"
        }
    }

    private func command(for query: String) -> AICommand? {
        if let parsed = AICommandParser.parse(query) { return parsed }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : .ask(trimmed)
    }

    /// `=` 前后提问属于自由文本路径，不受场景命令白名单限制。
    private static func isFreeTextQuery(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("=") || trimmed.hasSuffix("=")
    }

    private static func displayedCommand(_ query: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("/") else { return trimmed }
        let token = trimmed.dropFirst().split(separator: " ", maxSplits: 1).first.map(String.init) ?? ""
        return token.isEmpty ? trimmed : "/" + token
    }

    @objc private func runQuery() {
        let rawQuery = queryField.stringValue
        guard !isBusy, let command = command(for: rawQuery) else { return }
        if !Self.isFreeTextQuery(rawQuery),
           !SceneProfileEngine.isAICommandAllowed(rawQuery, allowedCommands: allowedAICommands) {
            statusLabel.stringValue = "当前场景不允许命令：\(Self.displayedCommand(rawQuery))"
            return
        }
        isBusy = true
        statusLabel.stringValue = "生成中…"
        lastCommand = command
        lastContext = AIContext(
            text: sourceText,
            selection: nil,
            appIdentifier: NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        )
        let snapshot = lastContext
        Task { [weak self] in
            guard let self, let executor = self.executor else { return }
            let outcome = await executor(command, snapshot)
            DispatchQueue.main.async {
                self.isBusy = false
                switch outcome {
                case .success(let result, let usedFallback):
                    self.present(result: result, status: usedFallback ? "本地后备结果（离线）" : nil)
                case .blocked(let category):
                    self.statusLabel.stringValue = "隐私拦截：\(MacAICoordinator.categoryTitle(category))，结果来自本地后备"
                case .failed(let message):
                    self.statusLabel.stringValue = "生成失败：\(message)"
                }
            }
        }
    }

    @objc private func insertResult() {
        delegate?.candidateAIPanel(self, apply: resultView.string, replaceSelection: false)
    }

    @objc private func replaceResult() {
        delegate?.candidateAIPanel(self, apply: resultView.string, replaceSelection: true)
    }

    @objc private func copyResult() {
        MacClipboard.copy(resultView.string)
        delegate?.candidateAIPanel(self, copy: resultView.string)
        statusLabel.stringValue = "已复制"
    }

    @objc private func regenerateResult() {
        guard let command = lastCommand else {
            statusLabel.stringValue = "请先运行一次指令"
            return
        }
        isBusy = false
        lastCommand = command
        runQuery()
    }

    @objc private func toggleEditMode() {
        resultView.isEditable.toggle()
        if resultView.isEditable {
            window?.makeFirstResponder(resultView)
            statusLabel.stringValue = "编辑态：可直接修改结果，Esc 返回"
        } else {
            statusLabel.stringValue = "只读结果"
        }
    }

    @objc private func cancel() {
        hide()
        delegate?.candidateAIPanelDidCancel(self)
    }
}

extension CandidateAIPanelController: AIResultTextViewDelegate {
    fileprivate func resultTextViewDidCancel(_ textView: AIResultTextView) { cancel() }

    fileprivate func resultTextViewDidRequestEdit(_ textView: AIResultTextView) {
        if !textView.isEditable { toggleEditMode() }
    }
}

private protocol AIResultTextViewDelegate: AnyObject {
    func resultTextViewDidCancel(_ textView: AIResultTextView)
    func resultTextViewDidRequestEdit(_ textView: AIResultTextView)
}

private final class AIResultTextView: NSTextView {
    weak var aiDelegate: AIResultTextViewDelegate?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            aiDelegate?.resultTextViewDidCancel(self)
            return
        }
        if event.keyCode == 48 && !isEditable {
            aiDelegate?.resultTextViewDidRequestEdit(self)
            return
        }
        super.keyDown(with: event)
    }
}
