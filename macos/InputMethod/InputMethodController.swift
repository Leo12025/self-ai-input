import AppKit
import InputMethodKit

@objc(InputMethodController)
public final class InputMethodController: IMKInputController {
    private var composition = ""
    private let inputDelegate = InputMethodDelegate()
    private var configuration = InputConfiguration.default
    private var commandRouter = CommandRouter()
    private var privacyGuard = PrivacyGuard()
    private var sceneEngine = SceneProfileEngine()
    private let pinyinEngine = PinyinEngine()
    private var aiService: any AICommandServicing = MockAIService()
    private let configManager: ConfigManager
    private var candidatesWindow: IMKCandidates?

    public override init!(server: IMKServer!, delegate: Any!, client: Any!) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.configManager = ConfigManager(
            store: FileConfigStore(directory: base.appendingPathComponent("InputMethodProduct", isDirectory: true))
        )
        super.init(server: server, delegate: delegate, client: client)
        candidatesWindow = IMKCandidates(
            server: server,
            panelType: kIMKSingleRowSteppingCandidatePanel
        )
        candidatesWindow?.setDismissesAutomatically(false)

        reloadConfiguration()
    }

    private func reloadConfiguration() {
        Task { [weak self] in
            guard let self else { return }
            let configuration = (try? await self.configManager.load(forceRefresh: true)) ?? self.configuration
            let phraseEngine = PhraseEngine(configuration: configuration)
            let service = AIServiceFactory.makeService(
                configuration: configuration.ai,
                secrets: KeychainSecretStore()
            )
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.configuration = configuration
                self.privacyGuard = PrivacyGuard(configuration: configuration.privacy)
                self.commandRouter = CommandRouter(
                    phraseEngine: phraseEngine,
                    privacyGuard: self.privacyGuard
                )
                self.sceneEngine = SceneProfileEngine(profiles: configuration.sceneProfiles)
                self.aiService = service
                self.refreshCandidates()
            }
        }
    }

    public override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        reloadConfiguration()
    }

    // MARK: - IMKServerInput

    public override func inputText(_ text: String!, client: Any!) -> Bool {
        guard let text, !text.isEmpty else { return false }

        if text == "\u{08}" || text == "\u{7F}" {
            deleteBackward()
            return true
        }
        if text == " " || text == "\r" || text == "\n" {
            commitComposition(self)
            return true
        }

        composition.append(text)
        updateMarkedText()
        refreshCandidates()
        return true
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

        let fieldType = configuration.privacy.privacyModeEnabled ? "password" : nil
        switch commandRouter.route(source, fieldType: fieldType) {
        case .ai(let routedCommand):
            let appIdentifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            let command = sceneEngine.apply(to: routedCommand, appIdentifier: appIdentifier)
            let context = AIContext(text: source, appIdentifier: appIdentifier)
            let service = aiService
            Task { [weak self] in
                do {
                    let result = try await service.run(command, context: context)
                    DispatchQueue.main.async { [weak self] in
                        self?.client()?.insertText(result.text, replacementRange: NSMakeRange(NSNotFound, 0))
                        self?.clearComposition()
                    }
                } catch {
                    DispatchQueue.main.async { [weak self] in
                        self?.client()?.insertText(source, replacementRange: NSMakeRange(NSNotFound, 0))
                        self?.clearComposition()
                    }
                }
            }

        case .phrase(let expansion):
            insertExpansion(expansion.text)
            clearComposition()

        case .blocked:
            // 敏感字段不做云端处理，直接上屏原文，避免把 AI 内容写入密码框。
            client()?.insertText(source, replacementRange: NSMakeRange(NSNotFound, 0))
            clearComposition()

        case .plain:
            let text = candidateStrings().first ?? source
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

    @objc(candidates:)
    public override func candidates(_ sender: Any!) -> [Any]! {
        let items = candidateStrings()
        candidatesWindow?.setCandidateData(items)
        return items
    }

    @objc(candidateSelected:)
    public override func candidateSelected(_ candidate: NSAttributedString!) {
        guard let text = candidate?.string, !text.isEmpty else { return }
        insertExpansion(text)
        clearComposition()
    }

    private func insertExpansion(_ text: String) {
        guard text.contains("{cursor}") else {
            client()?.insertText(text, replacementRange: NSMakeRange(NSNotFound, 0))
            return
        }
        let parts = text.split(separator: "{cursor}", omittingEmptySubsequences: false).map(String.init)
        client()?.insertText(parts.joined(), replacementRange: NSMakeRange(NSNotFound, 0))
    }

    public override func candidateSelectionChanged(_ candidateString: NSAttributedString!) {
        // 候选高亮变化暂不需要额外处理。
    }

    // MARK: - Private

    private func candidateStrings() -> [String] {
        guard !composition.isEmpty else { return [] }
        let phraseItems = configuration.phrases
            .filter { $0.isEnabled && $0.keyword.hasPrefix(composition) }
            .map { $0.expansion }
        let items = phraseItems + pinyinEngine.candidates(for: composition)
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    private func refreshCandidates() {
        let items = candidateStrings()
        candidatesWindow?.setCandidateData(items)
        if items.isEmpty {
            candidatesWindow?.hide()
        } else {
            candidatesWindow?.show()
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
        candidatesWindow?.hide()
        client()?.setMarkedText(
            "" as NSString,
            selectionRange: NSRange(location: 0, length: 0),
            replacementRange: NSMakeRange(NSNotFound, 0)
        )
        updateComposition()
    }
}
