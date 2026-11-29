import AppKit
import InputMethodKit

/// IMKTextInput 的 Swift 接口未暴露 setSelectedRange:，对实现该方法的客户端按 ObjC 选择器调用。
@objc private protocol IMKSelectionSettable: AnyObject {
    func setSelectedRange(_ range: NSRange)
}

/// NSTextInputClient 客户端普遍实现 doCommandBySelector:，用于光标移动降级。
@objc private protocol IMKCommandDispatching: AnyObject {
    func doCommandBySelector(_ selector: Selector)
}

@objc(InputMethodController)
public final class InputMethodController: IMKInputController {
    private var composition = ""
    private let inputDelegate = InputMethodDelegate()
    private var configuration = InputConfiguration.default
    private var commandRouter = CommandRouter()
    private var privacyGuard = PrivacyGuard()
    private var sceneEngine = SceneProfileEngine()
    private var pinyinEngine = PinyinEngine()
    private var aiService: any AICommandServicing = MockAIService()
    private let configManager: ConfigManager
    private let sessionContextStore = SessionContextStore()
    private lazy var aiCoordinator = MacAICoordinator(
        configManager: configManager,
        sessionContextStore: sessionContextStore
    )
    private var candidatesWindow: IMKCandidates?
    private let candidatePanel = CandidatePanelController()
    private let aiPanel = CandidateAIPanelController()
    private var refreshToken = 0
    private var isRunningScript = false
    private let efficiencyStats = EfficiencyStatsStore.shared

    public override init!(server: IMKServer!, delegate: Any!, client: Any!) {
        self.configManager = MacInputSupport.makeConfigManager(
            sessionContextStore: sessionContextStore
        )
        super.init(server: server, delegate: delegate, client: client)
        candidatesWindow = IMKCandidates(
            server: server,
            panelType: kIMKSingleRowSteppingCandidatePanel
        )
        candidatesWindow?.setDismissesAutomatically(false)

        candidatePanel.delegate = self
        aiPanel.delegate = self
        aiPanel.executor = { [weak self] command, context in
            guard let self else { return .failed("输入法会话已结束") }
            return await self.aiCoordinator.run(
                command: command,
                text: context.text,
                selection: context.selection,
                precedingText: self.currentContext().precedingText,
                appIdentifier: context.appIdentifier
            )
        }

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(configurationDidChange(_:)),
            name: ConfigDidChangeNotification.name,
            object: nil
        )
        reloadConfiguration()
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
        candidatePanel.hide()
        aiPanel.hide()
    }

    @objc private func configurationDidChange(_ notification: Notification) {
        reloadConfiguration()
    }

    private func reloadConfiguration() {
        Task { [weak self] in
            guard let self else { return }
            let configuration = await self.aiCoordinator.configuration(forceRefresh: true)
            let phraseEngine = PhraseEngine(configuration: configuration)
            let service = AIServiceFactory.makeService(
                configuration: configuration.ai,
                secrets: MacInputSupport.secretStore
            )
            let guardRail = PrivacyGuard(configuration: configuration.privacy)
            let router = CommandRouter(phraseEngine: phraseEngine, privacyGuard: guardRail)
            let scene = SceneProfileEngine(profiles: configuration.sceneProfiles)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.configuration = configuration
                self.privacyGuard = guardRail
                self.commandRouter = router
                self.sceneEngine = scene
                self.aiService = service
                // 方案切换后立即用新引擎生成候选。
                self.pinyinEngine = PinyinEngine(scheme: configuration.inputScheme)
                self.refreshCandidates()
            }
        }
    }

    public override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        reloadConfiguration()
    }

    public override func deactivateServer(_ sender: Any!) {
        candidatePanel.hide()
        aiPanel.hide()
        super.deactivateServer(sender)
    }

    // MARK: - IMKServerInput

    public override func inputText(_ text: String!, client: Any!) -> Bool {
        guard let text, !text.isEmpty else { return false }

        if text == "\u{08}" || text == "\u{7F}" {
            deleteBackward()
            return true
        }
        if text == " " || text == "\t" {
            return handleDelimiter(text)
        }
        if text == "\r" || text == "\n" {
            commitComposition(self)
            return true
        }

        composition.append(text)
        candidatePanel.clearStatus()
        updateMarkedText()
        refreshCandidates()
        return true
    }

    /// 方向键/Enter/Esc/Tab 由自绘面板处理，其余交回 IMK 默认流程。
    public override func handle(_ event: NSEvent, client clientObject: Any!) -> Bool {
        guard candidatePanel.isVisible, !composition.isEmpty else {
            return super.handle(event, client: clientObject)
        }
        switch event.keyCode {
        case 125: // ↓
            candidatePanel.moveSelection(1)
            return true
        case 126: // ↑：首行继续上拉展开完整候选
            if candidatePanel.currentCandidates.count > 5 {
                candidatePanel.expandToFullList()
            } else {
                candidatePanel.moveSelection(-1)
            }
            return true
        case 123: // ←：等价于候选左滑“更多”
            candidatePanel.showMore()
            return true
        case 36, 76:
            candidatePanel.selectCurrent()
            return true
        case 53:
            candidatePanel.cancel()
            clearComposition()
            return true
        case 48:
            candidatePanel.showMore()
            return true
        default:
            return super.handle(event, client: clientObject)
        }
    }

    public override func didCommand(by selector: Selector!, client: Any!) -> Bool {
        if selector == #selector(NSResponder.deleteBackward(_:)) {
            deleteBackward()
            return true
        }
        if selector == #selector(NSResponder.insertNewline(_:)) ||
            selector == #selector(NSResponder.insertTab(_:)) {
            commitComposition(self)
            return true
        }
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            clearComposition()
            return true
        }
        return false
    }

    public override func commitComposition(_ sender: Any!) {
        let source = composition
        guard !source.isEmpty else { return }

        let snapshot = currentContext()
        if runScriptIfNeeded(source, snapshot: snapshot) { return }
        var detectedFieldType = aiCoordinator.detectFieldType(
            text: source,
            precedingText: snapshot.precedingText,
            appIdentifier: snapshot.appIdentifier
        )
        if configuration.privacy.privacyModeEnabled { detectedFieldType = "password" }
        let decision = privacyGuard.canUseCloud(
            text: source,
            fieldType: detectedFieldType,
            detectedFieldType: detectedFieldType
        )
        let route = commandRouter.route(
            source,
            fieldType: detectedFieldType,
            appIdentifier: snapshot.appIdentifier
        )
        let trimmedSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if AICommandParser.parse(source) != nil,
           !trimmedSource.hasPrefix("="), !trimmedSource.hasSuffix("="),
           !sceneEngine.isAICommandAllowed(source, appIdentifier: snapshot.appIdentifier) {
            candidatePanel.setStatus("当前场景不允许该 AI 命令")
        }

        let stats = efficiencyStats
        let statisticsSensitive = !decision.allowed || detectedFieldType != nil

        switch route {
        case .ai(let routedCommand):
            if !decision.allowed, let category = decision.blockedCategory {
                showBlocked(category)
                Task { await stats.recordBlocked() }
                insertExpansion(source)
                clearComposition()
                return
            }
            let command = sceneEngine.apply(to: routedCommand, appIdentifier: snapshot.appIdentifier)
            let coordinator = aiCoordinator
            Task { [weak self] in
                let outcome = await coordinator.run(
                    command: command,
                    text: source,
                    selection: snapshot.selectedText,
                    precedingText: snapshot.precedingText,
                    appIdentifier: snapshot.appIdentifier
                )
                switch outcome {
                case .success(let result, let usedFallback):
                    await stats.recordCommit(characterCount: result.text.count, category: .ai)
                    await stats.recordAIUsage(
                        command: command.caseName,
                        estimatedSavedSeconds: command.estimatedSavedSeconds,
                        applied: true,
                        usedFallback: usedFallback
                    )
                case .blocked:
                    await stats.recordBlocked()
                case .failed:
                    break
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    switch outcome {
                    case .success(let result, let usedFallback):
                        self.insertExpansion(result.text)
                        if usedFallback {
                            self.candidatePanel.setStatus("本地后备结果（离线）")
                        }
                    case .blocked(let category):
                        self.showBlocked(category)
                        self.insertExpansion(source)
                    case .failed:
                        self.insertExpansion(source)
                    }
                    self.clearComposition()
                }
            }

        case .phrase(let expansion):
            Task {
                await stats.recordCommit(
                    characterCount: expansion.text.count,
                    category: .phrase,
                    phraseKeyword: statisticsSensitive ? nil : expansion.matchedKeyword,
                    isSensitive: statisticsSensitive
                )
            }
            clearComposition()
            insertExpansion(expansion)

        case .blocked(let category):
            showBlocked(category)
            Task { await stats.recordBlocked() }
            // 敏感字段不做云端处理，直接上屏原文，避免把 AI 内容写入密码框。
            insertExpansion(source)
            clearComposition()

        case .plain:
            let text = candidatePanel.selectedCandidate
                ?? candidateStrings().first
                ?? source
            Task {
                await stats.recordCommit(
                    characterCount: text.count,
                    category: .plain,
                    isSensitive: statisticsSensitive
                )
            }
            recordSelection(text, pinyin: source)
            insertExpansion(text)
            clearComposition()
        }
    }

    public override func composedString(_ sender: Any!) -> Any! {
        composition as NSString
    }

    public override func originalString(_ sender: Any!) -> NSAttributedString! {
        NSAttributedString(string: composition)
    }

    /// 兼容旧调用方：IMKCandidates 数据仍然同步更新。
    @objc(candidates:)
    public override func candidates(_ sender: Any!) -> [Any]! {
        let items = candidateStrings()
        candidatesWindow?.setCandidateData(items)
        candidatesWindow?.show(kIMKSingleRowSteppingCandidatePanel)
        return items
    }

    @objc(candidateSelected:)
    public override func candidateSelected(_ candidate: NSAttributedString!) {
        guard let text = candidate?.string, !text.isEmpty else { return }
        recordSelection(text, pinyin: composition)
        insertExpansion(text)
        clearComposition()
    }

    public override func candidateSelectionChanged(_ candidateString: NSAttributedString!) {
        // IMKCandidates 的兼容回调：自绘面板自行维护高亮，这里不重复处理。
        _ = candidateString
    }

    // MARK: - Private

    private func currentContext() -> MacInputContext {
        var snapshot = currentMacInputContext(client: client())
        if snapshot.appIdentifier == nil {
            snapshot.appIdentifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        }
        return snapshot
    }

    private func allowedAICommandsForCurrentScene() -> [String] {
        sceneEngine.allowedAICommands(for: currentContext().appIdentifier)
    }

    /// 与 PhraseEngine 一致：当前场景组没有启用短语时回退“默认”组。
    private func scenePhrases(for appIdentifier: String?) -> [Phrase] {
        let enabled = configuration.phrases.filter(\.isEnabled)
        let group = sceneEngine.phraseGroup(for: appIdentifier)
        let candidates = enabled.filter { $0.group == group }
        return candidates.isEmpty ? enabled.filter { $0.group == "默认" } : candidates
    }

    private func handleDelimiter(_ delimiter: String) -> Bool {
        let phraseEngine = PhraseEngine(configuration: configuration)
        var buffer = CompositionBuffer(text: composition, phraseEngine: phraseEngine)
        if let expansion = buffer.commitOrAppend(delimiter: delimiter) {
            composition = ""
            updateMarkedText()
            insertExpansion(expansion)
            refreshCandidates()
            return true
        }
        commitComposition(self)
        client()?.insertText(delimiter, replacementRange: NSMakeRange(NSNotFound, 0))
        return true
    }

    /// 命中已启用脚本时接管本次提交，按 ScriptResult.actionHints 执行平台动作。
    private func runScriptIfNeeded(_ source: String, snapshot: MacInputContext) -> Bool {
        guard !isRunningScript else { return false }
        guard let script = configuration.scripts.first(where: {
            $0.isEnabled && !$0.trigger.isEmpty && source.hasSuffix($0.trigger)
        }) else { return false }

        isRunningScript = true
        clearComposition()
        let service = MacCoordinatorAIService(
            coordinator: aiCoordinator,
            text: source,
            selection: snapshot.selectedText,
            precedingText: snapshot.precedingText,
            appIdentifier: snapshot.appIdentifier
        )
        let context = AIContext(
            text: source,
            selection: snapshot.selectedText,
            appIdentifier: snapshot.appIdentifier,
            tone: sceneEngine.profile(for: snapshot.appIdentifier).tone
        )
        Task { [weak self] in
            do {
                let results = try await ScriptEngine().run(script, context: context, aiService: service)
                DispatchQueue.main.async { self?.applyScriptResults(results, source: source) }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.isRunningScript = false
                    self.candidatePanel.setStatus("脚本执行失败：\(error.localizedDescription)")
                }
            }
        }
        return true
    }

    private func applyScriptResults(_ results: [ScriptResult], source: String) {
        for result in results {
            if result.isNextField {
                client()?.insertText("\n", replacementRange: NSMakeRange(NSNotFound, 0))
            }
            if result.isCopy {
                MacClipboard.copy(result.text.isEmpty ? source : result.text)
            }
            if result.isClearContext {
                Task { [weak self] in await self?.aiCoordinator.clearSessionContext() }
            }
            if !result.text.isEmpty && (result.actionHints.isEmpty || result.actionHints.contains(.insert)) {
                client()?.insertText(result.text, replacementRange: NSMakeRange(NSNotFound, 0))
            }
        }
        isRunningScript = false
    }

    private func candidateStrings() -> [String] {
        guard !composition.isEmpty else { return [] }
        let phraseItems = scenePhrases(for: currentContext().appIdentifier)
            .filter { $0.keyword.hasPrefix(composition) }
            .map { $0.expansion }
        let items = phraseItems + pinyinEngine.candidates(for: composition)
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    /// 上下文感知候选：个人词频重排 + 云端词典（通过隐私检测后才查询）。
    private func personalizedCandidates() async -> [String] {
        guard !composition.isEmpty else { return [] }
        let snapshot = currentContext()
        let context = PinyinContext(
            precedingText: snapshot.precedingText,
            appIdentifier: snapshot.appIdentifier
        )
        var frequency: [String: Double]?
        if configuration.userDictionary.personalFrequencyEnabled {
            frequency = await MacInputSupport.userDictionary.frequencyMap(for: composition)
        }
        var items = scenePhrases(for: snapshot.appIdentifier)
            .filter { $0.keyword.hasPrefix(composition) }
            .map { $0.expansion }
        items += pinyinEngine.candidates(
            for: composition,
            context: context,
            userDictionary: frequency
        )

        if configuration.cloudDictionary.enabled {
            var detected = aiCoordinator.detectFieldType(
                text: composition,
                precedingText: snapshot.precedingText,
                appIdentifier: snapshot.appIdentifier
            )
            if configuration.privacy.privacyModeEnabled { detected = "password" }
            let decision = privacyGuard.canUseCloud(
                text: composition,
                fieldType: detected,
                detectedFieldType: detected
            )
            if !decision.allowed, let category = decision.blockedCategory {
                showBlocked(category)
            } else if let endpoint = configuration.cloudDictionary.endpointURL, !endpoint.isEmpty {
                let client = CloudDictionaryClient(endpointURL: endpoint)
                let remote = await client.candidates(for: composition)
                items += remote
            }
        }

        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    private func refreshCandidates() {
        refreshToken += 1
        let token = refreshToken
        Task { [weak self] in
            guard let self else { return }
            let items = await self.personalizedCandidates()
            guard token == self.refreshToken else { return }
            DispatchQueue.main.async { [weak self] in
                guard let strongSelf = self, !strongSelf.composition.isEmpty else {
                    self?.candidatePanel.hide()
                    return
                }
                strongSelf.candidatesWindow?.setCandidateData(items)
                if items.isEmpty {
                    strongSelf.candidatePanel.hide()
                    strongSelf.candidatesWindow?.hide()
                } else {
                    strongSelf.candidatePanel.update(items)
                    let caret = strongSelf.client()?.firstRect(
                        forCharacterRange: NSMakeRange(0, 0),
                        actualRange: nil
                    )
                    strongSelf.candidatePanel.show(at: caret)
                }
            }
        }
    }

    private func recordSelection(_ candidate: String, pinyin: String) {
        guard configuration.userDictionary.learningEnabled else { return }
        Task {
            await MacInputSupport.userDictionary.recordSelection(pinyin: pinyin, candidate: candidate)
        }
    }

    private func showBlocked(_ category: SensitiveCategory) {
        candidatePanel.setStatus(aiCoordinator.postBlocked(category))
        MacHaptics.tap(enabled: configuration.gesture.hapticsEnabled)
    }

    private func statisticsSensitive(for text: String) -> Bool {
        let snapshot = currentContext()
        return configuration.privacy.privacyModeEnabled
            || aiCoordinator.detectFieldType(
                text: text,
                precedingText: snapshot.precedingText,
                appIdentifier: snapshot.appIdentifier
            ) != nil
    }

    private func insertExpansion(_ text: String) {
        guard text.contains("{cursor}") else {
            client()?.insertText(text, replacementRange: NSMakeRange(NSNotFound, 0))
            return
        }
        let parts = text.split(separator: "{cursor}", omittingEmptySubsequences: false).map(String.init)
        client()?.insertText(parts.joined(), replacementRange: NSMakeRange(NSNotFound, 0))
    }

    /// 短语展开专用路径：上屏后把光标放到 PhraseEngine 已计算好的 cursorOffset。
    private func insertExpansion(_ result: ExpansionResult) {
        guard let offset = result.cursorOffset else {
            insertExpansion(result.text)
            return
        }

        var previousLocation: Int?
        if let previousSelection = client()?.selectedRange(),
           previousSelection.location != NSNotFound {
            previousLocation = previousSelection.location
        }
        client()?.insertText(result.text, replacementRange: NSMakeRange(NSNotFound, 0))

        let clampedOffset = min(max(offset, 0), result.text.count)
        let trailingCount = result.text.count - clampedOffset
        guard trailingCount > 0, let target = client() else { return }

        let base: Int?
        if let previousLocation {
            base = previousLocation
        } else {
            let current = target.selectedRange()
            base = current.location != NSNotFound
                ? current.location + current.length - result.text.utf16.count
                : nil
        }

        if let base, base >= 0, let settable = target as? IMKSelectionSettable {
            let utf16Offset = result.text.prefix(clampedOffset).utf16.count
            settable.setSelectedRange(NSMakeRange(base + utf16Offset, 0))
            return
        }

        // 部分客户端不实现 setSelectedRange:，退化为按字符左移光标。
        if let dispatcher = target as? IMKCommandDispatching {
            let moveLeft = NSSelectorFromString("moveLeft:")
            for _ in 0..<trailingCount {
                dispatcher.doCommandBySelector(moveLeft)
            }
        }
    }

    private func deleteBackward() {
        guard !composition.isEmpty else { return }
        composition.removeLast()
        updateMarkedText()
        refreshCandidates()
    }

    private func updateMarkedText() {
        client()?.setMarkedText(
            composition as NSString,
            selectionRange: NSRange(location: composition.utf16.count, length: 0),
            replacementRange: NSMakeRange(NSNotFound, 0)
        )
        updateComposition()
    }

    private func clearComposition() {
        composition = ""
        candidatePanel.clearStatus()
        candidatePanel.hide()
        candidatesWindow?.hide()
        client()?.setMarkedText(
            "" as NSString,
            selectionRange: NSRange(location: 0, length: 0),
            replacementRange: NSMakeRange(NSNotFound, 0)
        )
        updateComposition()
    }
}

// MARK: - CandidatePanelDelegate

extension InputMethodController: CandidatePanelDelegate {
    public func candidatePanel(_ panel: CandidatePanelController, didSelect candidate: String, at index: Int) {
        let stats = efficiencyStats
        let isSensitive = statisticsSensitive(for: candidate)
        Task {
            await stats.recordCommit(characterCount: candidate.count, category: .plain, isSensitive: isSensitive)
        }
        recordSelection(candidate, pinyin: composition)
        MacHaptics.tap(enabled: configuration.gesture.hapticsEnabled)
        insertExpansion(candidate)
        clearComposition()
    }

    public func candidatePanel(_ panel: CandidatePanelController, didRequestAI action: CandidateAIAction, for candidate: String) {
        switch action {
        case .copy:
            MacClipboard.copy(candidate)
            panel.setStatus("已复制：\(candidate)")
        case .regenerate:
            aiPanel.show(
                query: "=请重新生成这条内容的不同版本：\(candidate)",
                source: candidate,
                allowedAICommands: allowedAICommandsForCurrentScene()
            )
        case .polish, .translate, .reply:
            let command: AICommand
            let allowedTokens: [String]
            switch action {
            case .polish:
                command = .polish(candidate)
                allowedTokens = ["/润色"]
            case .translate:
                command = .translate(candidate)
                allowedTokens = ["/翻译"]
            case .reply:
                command = .reply(candidate, tone: .concise)
                allowedTokens = ["/回复", "/高情商"]
            default: return
            }
            let snapshot = currentContext()
            guard allowedTokens.contains(where: {
                sceneEngine.isAICommandAllowed($0, appIdentifier: snapshot.appIdentifier)
            }) else {
                let message = "当前场景不允许命令：\(allowedTokens.first ?? "")"
                panel.setStatus(message)
                if aiPanel.isVisible { aiPanel.presentStatus(message) }
                return
            }
            let coordinator = aiCoordinator
            panel.setStatus("AI 处理中…")
            Task { [weak self] in
                let outcome = await coordinator.run(
                    command: command,
                    text: candidate,
                    selection: nil,
                    precedingText: snapshot.precedingText,
                    appIdentifier: snapshot.appIdentifier
                )
                DispatchQueue.main.async {
                    switch outcome {
                    case .success(let result, let usedFallback):
                        panel.setStatus(usedFallback ? "本地后备结果（离线）" : "AI 结果已就绪")
                        self?.aiPanel.present(
                            result: result,
                            status: usedFallback ? "本地后备结果（离线）" : nil
                        )
                        self?.aiPanel.show(
                            source: candidate,
                            allowedAICommands: self?.sceneEngine.allowedAICommands(for: snapshot.appIdentifier) ?? []
                        )
                    case .blocked(let category):
                        panel.setStatus("隐私拦截：\(MacAICoordinator.categoryTitle(category))")
                    case .failed(let message):
                        panel.setStatus("AI 失败：\(message)")
                    }
                }
            }
        }
    }

    public func candidatePanelDidRequestMore(_ panel: CandidatePanelController) {
        MacHaptics.tap(enabled: configuration.gesture.hapticsEnabled)
    }

    public func candidatePanelDidRequestAIPanel(_ panel: CandidatePanelController) {
        let source = panel.selectedCandidate ?? composition
        aiPanel.show(
            query: nil,
            source: source,
            allowedAICommands: allowedAICommandsForCurrentScene()
        )
    }

    public func candidatePanelDidCancel(_ panel: CandidatePanelController) {
        clearComposition()
    }

    public func candidatePanel(_ panel: CandidatePanelController, didHighlight candidate: String) {
        // 高亮仅更新自绘面板；IMKCandidates 的选择变化仍由系统回调兼容处理。
    }
}

// MARK: - CandidateAIPanelDelegate

extension InputMethodController: CandidateAIPanelDelegate {
    public func candidateAIPanel(_ panel: CandidateAIPanelController, apply text: String, replaceSelection: Bool) {
        guard !text.isEmpty else { return }
        let stats = efficiencyStats
        Task {
            await stats.recordCommit(characterCount: text.count, category: .ai)
            await stats.recordAIUsage(
                command: "candidatePanel",
                estimatedSavedSeconds: 20,
                applied: true,
                usedFallback: false
            )
        }
        if replaceSelection {
            let snapshot = currentContext()
            if let range = client()?.selectedRange(), range.length > 0 {
                client()?.insertText(text, replacementRange: range)
            } else if !composition.isEmpty {
                client()?.insertText(text, replacementRange: NSMakeRange(NSNotFound, 0))
                clearComposition()
            } else {
                _ = snapshot
                client()?.insertText(text, replacementRange: NSMakeRange(NSNotFound, 0))
            }
        } else {
            client()?.insertText(text, replacementRange: NSMakeRange(NSNotFound, 0))
        }
    }

    public func candidateAIPanel(_ panel: CandidateAIPanelController, copy text: String) {
        MacClipboard.copy(text)
        candidatePanel.setStatus("AI 结果已复制")
    }

    public func candidateAIPanelDidCancel(_ panel: CandidateAIPanelController) {
        // 结果面板关闭不影响当前拼音组合。
    }
}
