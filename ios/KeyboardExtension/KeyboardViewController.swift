import UIKit

/// iOS 键盘扩展：候选提示、按键视图、长按变体与空格触控板。
public final class KeyboardViewController: UIInputViewController {
    private var configuration = InputConfiguration.default
    private var composition = CompositionBuffer()
    private var hotzoneEngine = HotzoneEngine(layout: .iPhonePortrait)
    private var gestureMachine = GestureStateMachine()
    private var commandRouter = CommandRouter()
    private var privacyGuard = PrivacyGuard()
    private var sceneEngine = SceneProfileEngine()
    private var aiService: any AICommandServicing = MockAIService()
    private let pinyinEngine = PinyinEngine()
    private lazy var configManager: ConfigManager = {
        let fallback = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = AppGroup.containerURL() ?? fallback
        return ConfigManager(store: FileConfigStore(directory: directory))
    }()

    private let suggestionLabel = UILabel()
    private let candidateScrollView = UIScrollView()
    private let candidateStackView = UIStackView()
    private var candidateButtons: [UIButton] = []
    private var currentCandidates: [String] = []
    private let aiButton = UIButton(type: .system)
    private let keysContainer = UIView()
    private let trackpadView = UIView()
    private let trackpadLabel = UILabel()
    private var letterButtons: [UIButton] = []
    private var isShifted = false
    private var isTrackpad = false
    private var isSelection = false
    private var lastSpaceTap: TimeInterval = 0

    public override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        updateSuggestions()

        reloadConfiguration()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadConfiguration()
    }

    private func reloadConfiguration() {
        Task { [weak self] in
            guard let self else { return }
            let configuration = (try? await self.configManager.load(forceRefresh: true)) ?? self.configuration
            let phraseEngine = PhraseEngine(configuration: configuration)
            let service = AIServiceFactory.makeService(
                configuration: configuration.ai,
                secrets: KeychainSecretStore(accessGroup: AppGroup.keychainAccessGroup)
            )
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.configuration = configuration
                self.composition = CompositionBuffer(phraseEngine: phraseEngine)
                self.gestureMachine = GestureStateMachine(configuration: configuration.gesture)
                self.hotzoneEngine = HotzoneEngine(
                    layout: .iPhonePortrait,
                    dynamicHotzoneEnabled: configuration.gesture.dynamicHotzoneEnabled
                )
                self.privacyGuard = PrivacyGuard(configuration: configuration.privacy)
                self.commandRouter = CommandRouter(
                    phraseEngine: phraseEngine,
                    privacyGuard: self.privacyGuard
                )
                self.sceneEngine = SceneProfileEngine(profiles: configuration.sceneProfiles)
                self.aiService = service
                self.updateSuggestions()
            }
        }
    }

    // MARK: - UI

    private func buildUI() {
        view.backgroundColor = UIColor.systemGray5

        suggestionLabel.translatesAutoresizingMaskIntoConstraints = false
        suggestionLabel.font = .systemFont(ofSize: 13)
        suggestionLabel.textColor = .secondaryLabel
        suggestionLabel.textAlignment = .center
        view.addSubview(suggestionLabel)

        candidateScrollView.translatesAutoresizingMaskIntoConstraints = false
        candidateScrollView.showsHorizontalScrollIndicator = false
        candidateScrollView.isHidden = true
        view.addSubview(candidateScrollView)

        candidateStackView.axis = .horizontal
        candidateStackView.alignment = .center
        candidateStackView.spacing = 10
        candidateStackView.translatesAutoresizingMaskIntoConstraints = false
        candidateScrollView.addSubview(candidateStackView)

        aiButton.translatesAutoresizingMaskIntoConstraints = false
        aiButton.setTitle("AI", for: .normal)
        aiButton.titleLabel?.font = .boldSystemFont(ofSize: 13)
        aiButton.addTarget(self, action: #selector(aiButtonTapped), for: .touchUpInside)
        view.addSubview(aiButton)

        keysContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keysContainer)

        trackpadView.translatesAutoresizingMaskIntoConstraints = false
        trackpadView.backgroundColor = UIColor.systemGray4
        trackpadView.isHidden = true
        view.addSubview(trackpadView)

        trackpadLabel.translatesAutoresizingMaskIntoConstraints = false
        trackpadLabel.text = "触控板模式 · 滑动移动光标"
        trackpadLabel.font = .systemFont(ofSize: 14)
        trackpadLabel.textColor = .secondaryLabel
        trackpadLabel.textAlignment = .center
        trackpadView.addSubview(trackpadLabel)

        NSLayoutConstraint.activate([
            suggestionLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            suggestionLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            suggestionLabel.trailingAnchor.constraint(equalTo: aiButton.leadingAnchor, constant: -4),
            suggestionLabel.heightAnchor.constraint(equalToConstant: 26),

            candidateScrollView.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            candidateScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            candidateScrollView.trailingAnchor.constraint(equalTo: aiButton.leadingAnchor, constant: -4),
            candidateScrollView.heightAnchor.constraint(equalToConstant: 26),

            candidateStackView.topAnchor.constraint(equalTo: candidateScrollView.contentLayoutGuide.topAnchor),
            candidateStackView.leadingAnchor.constraint(equalTo: candidateScrollView.contentLayoutGuide.leadingAnchor),
            candidateStackView.trailingAnchor.constraint(equalTo: candidateScrollView.contentLayoutGuide.trailingAnchor),
            candidateStackView.bottomAnchor.constraint(equalTo: candidateScrollView.contentLayoutGuide.bottomAnchor),
            candidateStackView.heightAnchor.constraint(equalTo: candidateScrollView.frameLayoutGuide.heightAnchor),

            aiButton.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            aiButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            aiButton.widthAnchor.constraint(equalToConstant: 40),
            aiButton.heightAnchor.constraint(equalToConstant: 26),

            keysContainer.topAnchor.constraint(equalTo: view.topAnchor, constant: 38),
            keysContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
            keysContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
            keysContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),

            trackpadView.topAnchor.constraint(equalTo: keysContainer.topAnchor),
            trackpadView.leadingAnchor.constraint(equalTo: keysContainer.leadingAnchor),
            trackpadView.trailingAnchor.constraint(equalTo: keysContainer.trailingAnchor),
            trackpadView.bottomAnchor.constraint(equalTo: keysContainer.bottomAnchor),

            trackpadLabel.centerXAnchor.constraint(equalTo: trackpadView.centerXAnchor),
            trackpadLabel.centerYAnchor.constraint(equalTo: trackpadView.centerYAnchor)
        ])

        buildKeys()
        buildTrackpadGestures()
    }

    private func buildKeys() {
        let rows = [
            ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
            ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
            ["shift", "z", "x", "c", "v", "b", "n", "m", "delete"],
            ["globe", "space", "return"]
        ]

        let outerStack = UIStackView()
        outerStack.axis = .vertical
        outerStack.distribution = .fillEqually
        outerStack.spacing = 6
        outerStack.translatesAutoresizingMaskIntoConstraints = false
        keysContainer.addSubview(outerStack)
        NSLayoutConstraint.activate([
            outerStack.topAnchor.constraint(equalTo: keysContainer.topAnchor),
            outerStack.leadingAnchor.constraint(equalTo: keysContainer.leadingAnchor),
            outerStack.trailingAnchor.constraint(equalTo: keysContainer.trailingAnchor),
            outerStack.bottomAnchor.constraint(equalTo: keysContainer.bottomAnchor)
        ])

        for row in rows {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.distribution = .fillEqually
            rowStack.spacing = 4
            outerStack.addArrangedSubview(rowStack)

            for key in row {
                let button = makeKey(title: displayTitle(for: key))
                button.accessibilityIdentifier = key
                button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)

                if key.count == 1 {
                    let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(keyLongPressed(_:)))
                    recognizer.minimumPressDuration = 0.5
                    button.addGestureRecognizer(recognizer)
                    letterButtons.append(button)
                }
                if key == "space" {
                    let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(spaceLongPressed(_:)))
                    recognizer.minimumPressDuration = 0.5
                    button.addGestureRecognizer(recognizer)
                }
                rowStack.addArrangedSubview(button)
            }
        }
    }

    private func makeKey(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        button.backgroundColor = .systemBackground
        button.layer.cornerRadius = 6
        return button
    }

    private func displayTitle(for key: String) -> String {
        switch key {
        case "shift": return "⇧"
        case "delete": return "⌫"
        case "globe": return "🌐"
        case "space": return "空格"
        case "return": return "换行"
        default: return isShifted ? key.uppercased() : key
        }
    }

    private func buildTrackpadGestures() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(trackpadPanned(_:)))
        trackpadView.addGestureRecognizer(pan)

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(trackpadTapped))
        singleTap.numberOfTapsRequired = 1
        trackpadView.addGestureRecognizer(singleTap)

        let twoFingerTap = UITapGestureRecognizer(target: self, action: #selector(trackpadTwoFingerTapped))
        twoFingerTap.numberOfTapsRequired = 1
        twoFingerTap.numberOfTouchesRequired = 2
        trackpadView.addGestureRecognizer(twoFingerTap)
    }

    // MARK: - Actions

    @objc private func keyTapped(_ button: UIButton) {
        guard let key = button.accessibilityIdentifier else { return }

        if key == "space" {
            let now = Date().timeIntervalSince1970
            if now - lastSpaceTap < 0.3 {
                textDocumentProxy.insertText(". ")
                lastSpaceTap = 0
                return
            }
            lastSpaceTap = now
            if !composition.text.isEmpty, let candidate = currentCandidates.first {
                insertCandidate(candidate)
                return
            }
        }

        let zone: HotZone
        switch key {
        case "shift": zone = .shift
        case "delete": zone = .delete
        case "space": zone = .space
        case "globe", "return": zone = .globe
        default: zone = .letter(key)
        }

        if key == "return" {
            commitComposition()
            return
        }
        if key == "globe" {
            aiButton.isHidden.toggle()
            return
        }
        if key == "shift" {
            isShifted.toggle()
            refreshKeyTitles()
        }

        let action = hotzoneEngine.action(
            for: zone,
            event: .tap(key: key),
            gesture: &gestureMachine
        )
        apply(action)
        updateSuggestions()
    }

    @objc private func keyLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began,
              let button = recognizer.view as? UIButton,
              let key = button.accessibilityIdentifier else { return }

        let action = hotzoneEngine.action(
            for: .letter(key),
            event: .longPress(key: key),
            elapsed: 0.6,
            gesture: &gestureMachine
        )
        apply(action)
        showVariantPopup(for: key, from: button)
    }

    @objc private func spaceLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        enterTrackpad()
    }

    @objc private func aiButtonTapped() {
        let source = (isSelection ? textDocumentProxy.selectedText : nil) ?? composition.text
        guard !source.isEmpty else {
            showStatus("没有可处理的文本")
            return
        }

        let fieldType = configuration.privacy.privacyModeEnabled ? "password" : nil
        let decision = privacyGuard.canUseCloud(text: source, fieldType: fieldType)
        guard decision.allowed else {
            showStatus("敏感内容已禁用云端 AI")
            return
        }

        guard let routed = commandRouter.route("/润色 \(source)", fieldType: fieldType).aiCommand else {
            showStatus("无法生成 AI 命令")
            return
        }
        let command = sceneEngine.apply(to: routed, appIdentifier: nil)

        let service = aiService
        let usesSelection = isSelection
        let context = AIContext(text: source, selection: usesSelection ? source : nil)
        Task { [weak self] in
            do {
                let result = try await service.run(command, context: context)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.replaceText(source, with: result.text, usesSelection: usesSelection)
                    self.showStatus(result.suggestions.first ?? "AI 已处理")
                    self.finishAI()
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.replaceText(source, with: source, usesSelection: usesSelection)
                    self.showStatus("AI 请求失败，已保留原文")
                    self.finishAI()
                }
            }
        }
    }

    @objc private func trackpadPanned(_ pan: UIPanGestureRecognizer) {
        let delta = pan.translation(in: trackpadView)
        let offset = Int(delta.x / 18)
        if offset != 0 {
            textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
            pan.setTranslation(.zero, in: trackpadView)
        }
    }

    @objc private func trackpadTapped() {
        guard isTrackpad, !isSelection else { return }
        exitTrackpad()
    }

    @objc private func trackpadTwoFingerTapped() {
        isSelection = true
        trackpadLabel.text = "选区模式 · 点击 AI 处理选中文本"
        aiButton.isHidden = false
    }

    // MARK: - Hotzone / composition

    /// 外部可用归一化坐标驱动热区（例如由自定义视图转发事件）。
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
        if let candidate = currentCandidates.first {
            insertCandidate(candidate)
            return
        }
        guard let result = composition.commit() else { return }
        textDocumentProxy.insertText(result.text)
        updateSuggestions()
    }

    @objc private func candidateTapped(_ button: UIButton) {
        guard currentCandidates.indices.contains(button.tag) else { return }
        insertCandidate(currentCandidates[button.tag])
    }

    private func insertCandidate(_ candidate: String) {
        let parts = candidate.split(separator: "{cursor}", omittingEmptySubsequences: false).map(String.init)
        textDocumentProxy.insertText(parts.joined())
        composition.clear()
        updateSuggestions()
    }

    public func handle(_ event: GestureEvent, elapsed: TimeInterval = 0) -> GestureAction {
        let action = gestureMachine.handle(event, elapsed: elapsed)
        apply(action)
        return action
    }

    private func apply(_ action: GestureAction) {
        switch action {
        case .input(let string):
            if string == ". " {
                textDocumentProxy.insertText(string)
            } else {
                composition.append(string)
            }
        case .deleteBackward, .clearComposition:
            _ = composition.handle(action)
        case .uppercaseNext:
            isShifted = true
            refreshKeyTitles()
        case .capsLock:
            isShifted.toggle()
            refreshKeyTitles()
        case .variantPanel(let key):
            if let button = letterButtons.first(where: { $0.accessibilityIdentifier == key }) {
                showVariantPopup(for: key, from: button)
            }
        case .trackpad:
            enterTrackpad()
        case .selection:
            isSelection = true
            trackpadLabel.text = "选区模式 · 点击 AI 处理选中文本"
            aiButton.isHidden = false
        case .aiPanel:
            aiButtonTapped()
        case .cursorMove(let dx, _):
            textDocumentProxy.adjustTextPosition(byCharacterOffset: Int(dx / 18))
        case .none:
            break
        }
        if let result = composition.commit() {
            textDocumentProxy.insertText(result.text)
            composition.clear()
        }
        updateSuggestions()
    }

    private func replaceText(_ original: String, with replacement: String, usesSelection: Bool) {
        if usesSelection {
            for _ in 0..<original.count { textDocumentProxy.deleteBackward() }
        }
        textDocumentProxy.insertText(replacement)
        if !usesSelection { composition.clear() }
    }

    private func finishAI() {
        isSelection = false
        updateSuggestions()
    }

    private func showStatus(_ text: String) {
        currentCandidates = []
        candidateScrollView.isHidden = true
        suggestionLabel.isHidden = false
        suggestionLabel.text = text
    }

    private func updateSuggestions() {
        let text = composition.text
        guard !text.isEmpty else {
            showStatus("长按空格进入触控板 · 长按候选调用 AI")
            return
        }

        let phraseCandidates = configuration.phrases
            .filter { $0.isEnabled && $0.keyword.hasPrefix(text) }
            .map { $0.expansion }
        let allCandidates = phraseCandidates + pinyinEngine.candidates(for: text)
        var seen = Set<String>()
        let unique = allCandidates.filter { seen.insert($0).inserted }

        guard !unique.isEmpty else {
            showStatus("继续输入，或按换行上屏")
            return
        }

        currentCandidates = Array(unique.prefix(8))
        candidateButtons.forEach { $0.removeFromSuperview() }
        candidateButtons = currentCandidates.enumerated().map { index, candidate in
            let button = UIButton(type: .system)
            button.setTitle(candidate, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 14, weight: index == 0 ? .semibold : .regular)
            button.setTitleColor(index == 0 ? .label : .secondaryLabel, for: .normal)
            button.tag = index
            button.addTarget(self, action: #selector(candidateTapped(_:)), for: .touchUpInside)
            candidateStackView.addArrangedSubview(button)
            return button
        }
        suggestionLabel.isHidden = true
        candidateScrollView.isHidden = false
        candidateScrollView.contentOffset = .zero
    }

    private func refreshKeyTitles() {
        for button in letterButtons {
            guard let key = button.accessibilityIdentifier else { continue }
            button.setTitle(displayTitle(for: key), for: .normal)
        }
    }

    private func showVariantPopup(for key: String, from button: UIButton) {
        let label = UILabel()
        label.text = variantText(for: key)
        label.font = .systemFont(ofSize: 14)
        label.textColor = .label
        label.backgroundColor = .systemBackground
        label.textAlignment = .center
        label.layer.cornerRadius = 8
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: button.topAnchor, constant: -6),
            label.widthAnchor.constraint(equalToConstant: 160),
            label.heightAnchor.constraint(equalToConstant: 34)
        ])
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            label.removeFromSuperview()
        }
    }

    private func variantText(for key: String) -> String {
        switch key {
        case "a": return "á à â ä ā ă ą"
        case "e": return "é è ê ë ē ě ę"
        case "i": return "í ì î ï ī ĭ"
        case "o": return "ó ò ô ö ō ŏ"
        case "u": return "ú ù û ü ū ŭ"
        case "n": return "ń ñ ņ"
        case "c": return "ć č ç"
        default: return "· ， ？ ！ （ ）"
        }
    }

    private func enterTrackpad() {
        isTrackpad = true
        isSelection = false
        keysContainer.isHidden = true
        trackpadView.isHidden = false
        trackpadLabel.text = "触控板模式 · 滑动移动光标"
    }

    private func exitTrackpad() {
        isTrackpad = false
        isSelection = false
        trackpadView.isHidden = true
        keysContainer.isHidden = false
    }
}
