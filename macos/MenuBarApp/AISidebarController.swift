import AppKit
import Foundation

/// 屏幕边缘/全局热键打开的真正浮动 AI 侧栏，而不是仅改变菜单栏标题。
public final class AISidebarController: NSWindowController {
    public static let shared = AISidebarController()

    private let queryField = NSTextField(string: "")
    private let sourceLabel = NSTextField(labelWithString: "")
    private let resultView = SidebarResultTextView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let executor = MenuBarAIExecutor()
    private let efficiencyStats = EfficiencyStatsStore.shared
    private var target = MenuTextAccess.capture()
    private var lastCommand: AICommand?
    private var lastUsedFallback = false
    private var isBusy = false

    private init() {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width: CGFloat = 420
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: screen.height - 80),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "AI 侧栏"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        super.init(window: panel)
        panel.contentView = buildContentView()
        resultView.sidebarDelegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func open(query: String? = nil, command: AICommand? = nil, selectedText: String? = nil) {
        target = MenuTextAccess.capture()
        let source = selectedText ?? target.snapshot.selectedText ?? ""
        sourceLabel.stringValue = source.isEmpty
            ? "上下文：当前输入（可用选中文本工具栏选择文本）"
            : "上下文：\(String(source.prefix(100)))"
        queryField.stringValue = query ?? command?.prompt ?? ""
        statusLabel.stringValue = "支持 /润色、/翻译、/总结、= 提问；Tab 编辑态，Esc 取消"
        positionAtScreenEdge()
        window?.orderFront(nil)
        window?.makeKeyAndOrderFront(nil)
        if let command {
            lastCommand = command
            run(command: command, source: source)
        } else if let query, !query.isEmpty {
            runQuery()
        }
    }

    /// 语音/OCR 结果先进入 AI 面板，由用户选择润色/翻译/总结/回复或插入。
    public func presentRecognition(_ result: RecognitionResult) {
        target = MenuTextAccess.capture()
        sourceLabel.stringValue = "识别来源：\(Self.sourceTitle(result.source)) · \(result.localeIdentifier)"
        queryField.stringValue = "/润色 "
        resultView.string = result.text
        lastCommand = nil
        statusLabel.stringValue = "识别完成；选择润色/翻译/总结/回复，或直接插入/复制"
        positionAtScreenEdge()
        window?.orderFront(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    /// 显示不进入结果区的临时状态消息。
    public func showStatus(_ text: String) {
        statusLabel.stringValue = text
        window?.orderFront(nil)
    }

    private static func sourceTitle(_ source: RecognitionSource) -> String {
        switch source {
        case .speech: return "语音听写"
        case .clipboardImage: return "剪贴板图片"
        case .imageFile: return "图片文件"
        case .screenSelection: return "屏幕选区"
        case .photoLibrary: return "相册"
        case .camera: return "相机"
        }
    }

    public override func close() {
        window?.orderOut(nil)
    }

    public var isVisible: Bool { window?.isVisible == true }

    private func positionAtScreenEdge() {
        guard let screen = NSScreen.main?.visibleFrame, let window else { return }
        let origin = CGPoint(
            x: max(screen.minX, screen.maxX - window.frame.width - 8),
            y: screen.minY + 40
        )
        window.setFrameOrigin(origin)
    }

    private func buildContentView() -> NSView {
        guard let window else { return NSView() }
        let container = NSView(frame: NSRect(x: 0, y: 0, width: window.contentLayoutRect.width,
                                             height: window.contentLayoutRect.height))
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        queryField.placeholderString = "输入问题或 /命令"
        queryField.font = .systemFont(ofSize: 13)
        sourceLabel.font = .systemFont(ofSize: 11)
        sourceLabel.textColor = .secondaryLabelColor
        sourceLabel.lineBreakMode = .byTruncatingTail
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.documentView = resultView
        scroll.translatesAutoresizingMaskIntoConstraints = false
        resultView.isEditable = false
        resultView.isSelectable = true
        resultView.font = .systemFont(ofSize: 13)
        resultView.textColor = .labelColor

        let runRow = NSStackView()
        runRow.orientation = .horizontal
        runRow.spacing = 6
        let runButton = NSButton(title: "运行", target: self, action: #selector(runQuery))
        runButton.bezelStyle = .rounded
        runRow.addArrangedSubview(queryField)
        runRow.addArrangedSubview(runButton)

        stack.addArrangedSubview(runRow)
        stack.addArrangedSubview(sourceLabel)
        stack.addArrangedSubview(scroll)
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(actionRow())

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -14),
            queryField.widthAnchor.constraint(equalToConstant: 300),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 240)
        ])
        return container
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

    private func command(for query: String) -> AICommand? {
        if let parsed = AICommandParser.parse(query) { return parsed }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : .ask(trimmed)
    }

    @objc private func runQuery() {
        guard !isBusy, let command = command(for: queryField.stringValue) else { return }
        run(command: command, source: target.snapshot.selectedText ?? "")
    }

    private func run(command: AICommand, source: String) {
        guard !isBusy else { return }
        isBusy = true
        lastCommand = command
        statusLabel.stringValue = "生成中…"
        let snapshot = target.snapshot
        let executor = self.executor
        let stats = efficiencyStats
        Task { [self] in
            let outcome = await executor.run(
                command: command,
                text: source.isEmpty ? (snapshot.value.isEmpty ? command.prompt : snapshot.value) : source,
                selection: snapshot.selectedText,
                precedingText: snapshot.precedingText,
                appIdentifier: snapshot.appIdentifier
            )
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isBusy = false
                switch outcome {
                case .success(let result, let usedFallback):
                    self.lastUsedFallback = usedFallback
                    self.resultView.string = result.text
                    if let suggestion = result.suggestions.first, result.text.isEmpty {
                        self.resultView.string = suggestion
                    }
                    self.statusLabel.stringValue = usedFallback
                        ? "网络不可用，已使用本地后备；Tab 编辑态 / Esc 取消"
                        : "完成；可插入、替换或复制"
                case .blocked(let category):
                    Task { await stats.recordBlocked() }
                    self.statusLabel.stringValue = "隐私拦截：\(MenuBarAIExecutor.title(category))，仅使用本地后备"
                case .failed(let message):
                    self.statusLabel.stringValue = "生成失败：\(message)"
                }
            }
        }
    }

    @objc private func insertResult() {
        applyResult(replaceSelection: false, successMessage: "已插入")
    }

    @objc private func replaceResult() {
        applyResult(replaceSelection: true, successMessage: "已替换选中文本")
    }

    private func applyResult(replaceSelection: Bool, successMessage: String) {
        let text = resultView.string
        let executor = self.executor
        let stats = efficiencyStats
        let commandName = lastCommand?.caseName ?? "aiPanel"
        let estimatedSeconds = lastCommand?.estimatedSavedSeconds ?? 30
        let usedFallback = lastUsedFallback
        Task {
            let clipboardProtection = (await executor.configuration()).privacy.clipboardProtection
            let inserted = MenuTextAccess.insert(
                text,
                into: target,
                replaceSelection: replaceSelection,
                allowClipboardFallback: !clipboardProtection
            )
            if inserted {
                await stats.recordCommit(characterCount: text.count, category: .ai)
                await stats.recordAIUsage(
                    command: commandName,
                    estimatedSavedSeconds: estimatedSeconds,
                    applied: true,
                    usedFallback: usedFallback
                )
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if inserted {
                    self.statusLabel.stringValue = successMessage
                } else {
                    // 只写剪贴板，不读取；受保护时由用户手动粘贴。
                    MenuTextAccess.copy(text)
                    self.statusLabel.stringValue = "已复制，请在目标应用中手动粘贴"
                }
            }
        }
    }

    @objc private func copyResult() {
        MenuTextAccess.copy(resultView.string)
        statusLabel.stringValue = "已复制"
    }

    @objc private func regenerateResult() {
        guard let command = lastCommand else {
            statusLabel.stringValue = "请先运行一次指令"
            return
        }
        isBusy = false
        run(command: command, source: target.snapshot.selectedText ?? "")
    }

    @objc private func toggleEditMode() {
        resultView.isEditable.toggle()
        if resultView.isEditable {
            window?.makeFirstResponder(resultView)
            statusLabel.stringValue = "编辑态：可修改结果；Esc 返回"
        } else {
            statusLabel.stringValue = "只读结果"
        }
    }

    @objc private func cancel() {
        close()
    }
}

extension AISidebarController: SidebarResultTextViewDelegate {
    fileprivate func resultTextViewDidCancel(_ textView: SidebarResultTextView) { close() }

    fileprivate func resultTextViewDidRequestEdit(_ textView: SidebarResultTextView) {
        if !textView.isEditable { toggleEditMode() }
    }
}

private protocol SidebarResultTextViewDelegate: AnyObject {
    func resultTextViewDidCancel(_ textView: SidebarResultTextView)
    func resultTextViewDidRequestEdit(_ textView: SidebarResultTextView)
}

private final class SidebarResultTextView: NSTextView {
    weak var sidebarDelegate: SidebarResultTextViewDelegate?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            sidebarDelegate?.resultTextViewDidCancel(self)
            return
        }
        if event.keyCode == 48 && !isEditable {
            sidebarDelegate?.resultTextViewDidRequestEdit(self)
            return
        }
        super.keyDown(with: event)
    }
}
