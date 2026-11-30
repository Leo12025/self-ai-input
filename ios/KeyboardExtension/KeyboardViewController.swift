import UIKit

/// iOS 键盘扩展：候选提示、真实热区按键、短语/脚本、显式 AI 与隐私手势。
/// 所有新增逻辑仅使用共享 InputCore API，不修改任何 Bundle ID 或宿主 App。
public final class KeyboardViewController: UIInputViewController,
    UIGestureRecognizerDelegate, CandidateOverlayViewDelegate, AIActionPanelViewDelegate
{
    // MARK: - Core state

    private var configuration = InputConfiguration.default
    private var composition = CompositionBuffer()
    private var phraseEngine = PhraseEngine()
    private var hotzoneEngine = HotzoneEngine(layout: .iPhonePortrait)
    private var gestureMachine = GestureStateMachine()
    private var commandRouter = CommandRouter()
    private var privacyGuard = PrivacyGuard()
    private var sceneEngine = SceneProfileEngine()
    private var scriptEngine = ScriptEngine()
    private var aiService: any AICommandServicing = MockAIService()
    private var pinyinEngine = PinyinEngine()
    private var cloudDictionaryClient: CloudDictionaryClient?

    private lazy var sessionContextStore = SessionContextStore()
    private lazy var configManager: ConfigManager = {
        let fallback = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = AppGroup.containerURL() ?? fallback
        return ConfigManager(store: FileConfigStore(directory: directory), sessionContextStore: sessionContextStore)
    }()
    private lazy var userDictionaryStore: UserDictionaryStore = {
        let fallback = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return UserDictionaryStore(directory: AppGroup.containerURL() ?? fallback)
    }()

    private var layoutState = KeyboardLayoutState()
    private var explicitTone: Tone?
    private var hasFullAccessCached = false
    private var aiControlsEnabled = false
    private var lastBounds: CGRect = .zero
    private var isCompactKeyboard: Bool { view.bounds.height < 300 }

    // MARK: - UI

    private let suggestionLabel = UILabel()
    private let candidateScrollView = UIScrollView()
    private let candidateStackView = UIStackView()
    private let expandCandidatesButton = UIButton(type: .system)
    private let aiButton = UIButton(type: .system)
    private let candidateOverlay = CandidateOverlayView()
    private let actionPanel = AIActionPanelView()
    private let keysContainer = UIView()
    private let trackpadView = UIView()
    private let trackpadLabel = UILabel()
    private let floatingAIToolbar = UIView()
    private var toolbarActions: [KeyboardPanelAction] = [.polish, .translate, .reply, .regenerate]
    private var toolbarButtons: [UIButton] = []
    private var selectionHandles: [UIView] = []
    private var keyPopupLabel: UILabel?
    private var variantPicker: UIView?
    private var variantLabels: [UILabel] = []
    private var variantKey: String?
    private var variantSelectionIndex: Int?
    private var deleteTimer: Timer?
    /// Darwin 跨进程配置通知观察者；viewDidLoad 注册一次，deinit 取消。
    private var configObserver: ConfigCrossProcessObserver?

    private var candidateButtons: [UIButton] = []
    private var currentCandidates: [String] = []
    private var allCandidates: [String] = []
    private var letterButtons: [UIButton] = []
    private var isShifted = false
    private var isTrackpad = false
    private var isSelection = false
    private var lastSpaceTap: TimeInterval = 0

    // MARK: - Touch / AI tracking

    private struct KeyTouchState {
        var startPoint: CGPoint = .zero
        var lastPoint: CGPoint = .zero
        var startTime: TimeInterval = 0
        var zone: HotZone = .candidateBar
        var lastQuickPathZone: HotZone?
    }

    private struct PendingAIRequest {
        let command: AICommand
        let sourceText: String
        let usesSelection: Bool
        let selection: String?
    }

    private enum PanelPurpose {
        case aiSource(String, Bool)
        case aiResult
        case globe
        case tone
    }

    private var keyTouchStates: [ObjectIdentifier: KeyTouchState] = [:]
    private var pendingTapZone: HotZone?
    private var panelPurpose: PanelPurpose = .globe
    private var panelGeneration: UInt = 0
    private var lastAIRequest: PendingAIRequest?
    private var lastAIResult: AIResult?
    private var isRunningAI = false
    private var isRunningScript = false

    private let impactFeedback = UIImpactFeedbackGenerator(style: .light)
    private let selectionFeedback = UISelectionFeedbackGenerator()

    private let defaultHint = "长按空格进入触控板 · 长按候选调用 AI"
    private var localModeMessage: String {
        hasFullAccessCached ? "云 AI 未配置，可使用本地后备" : "本地模式 · 无完全访问权限，云端 AI/词典已关闭"
    }

    // MARK: - Lifecycle

    public override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(configurationDidChange(_:)),
            name: ConfigDidChangeNotification.name,
            object: nil
        )
        // 容器 App 在另一个进程修改配置时通过 Darwin notification 广播；主队列回调后重载配置。
        if configObserver == nil {
            configObserver = ConfigDidChangeNotification.observeCrossProcess(on: .main) { [weak self] in
                self?.reloadConfiguration()
            }
        }
        buildUI()
        impactFeedback.prepare()
        selectionFeedback.prepare()
        updateAccessState()
        updateSuggestions()
        reloadConfiguration()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        configObserver?.cancel()
        configObserver = nil
    }

    @objc private func configurationDidChange(_ notification: Notification) {
        reloadConfiguration()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadConfiguration()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds != lastBounds else { return }
        lastBounds = view.bounds
        buildKeys()
        applyLayoutState()
    }

    private func reloadConfiguration() {
        Task { [weak self] in
            guard let self else { return }
            let loaded = (try? await self.configManager.load(forceRefresh: true)) ?? self.configuration
            let secrets = KeychainSecretStore(accessGroup: AppGroup.keychainAccessGroup)
            let service = AIServiceFactory.makeService(configuration: loaded.ai, secrets: secrets)

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.configuration = loaded
                self.phraseEngine = PhraseEngine(configuration: loaded)
                // 方案切换后立即用新引擎生成候选。
                self.pinyinEngine = PinyinEngine(scheme: loaded.inputScheme)
                self.composition = CompositionBuffer(text: self.composition.text, phraseEngine: self.phraseEngine)
                self.gestureMachine = GestureStateMachine(configuration: loaded.gesture)
                self.hotzoneEngine = HotzoneEngine(
                    layout: .iPhonePortrait,
                    dynamicHotzoneEnabled: loaded.gesture.dynamicHotzoneEnabled
                )
                self.privacyGuard = PrivacyGuard(configuration: loaded.privacy)
                self.commandRouter = CommandRouter(phraseEngine: self.phraseEngine, privacyGuard: self.privacyGuard)
                self.sceneEngine = SceneProfileEngine(profiles: loaded.sceneProfiles)
                self.aiService = service
                if loaded.cloudDictionary.enabled,
                   self.hasFullAccess,
                   let endpoint = loaded.cloudDictionary.endpointURL,
                   !endpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.cloudDictionaryClient = CloudDictionaryClient(endpointURL: endpoint)
                } else {
                    self.cloudDictionaryClient = nil
                }
                self.updateAccessState()
                self.updateSuggestions()
            }
        }
    }

    /// 无完全访问权限时进入明确的本地模式：云端 AI 与云词库按钮置灰。
    private func updateAccessState() {
        hasFullAccessCached = hasFullAccess
        let configured = AIServiceFactory.isConfigured(
            configuration: configuration.ai,
            secrets: KeychainSecretStore(accessGroup: AppGroup.keychainAccessGroup)
        )
        aiControlsEnabled = hasFullAccessCached && configured
        aiButton.isEnabled = aiControlsEnabled
        aiButton.alpha = aiControlsEnabled ? 1 : 0.4
        aiButton.setTitle(aiControlsEnabled ? "AI" : "本地", for: .normal)
        updateToolbarActions()
        if !hasFullAccessCached { showStatus(localModeMessage) }
    }

    // MARK: - UI construction

    private func buildUI() {
        view.backgroundColor = UIColor.systemGray5

        buildCandidateBar()
        buildKeys()
        buildTrackpad()
        buildPanels()
        buildTrackpadGestures()
    }

    private func buildCandidateBar() {
        suggestionLabel.translatesAutoresizingMaskIntoConstraints = false
        suggestionLabel.font = .systemFont(ofSize: 13)
        suggestionLabel.textColor = .secondaryLabel
        suggestionLabel.textAlignment = .center
        view.addSubview(suggestionLabel)

        candidateScrollView.translatesAutoresizingMaskIntoConstraints = false
        candidateScrollView.showsHorizontalScrollIndicator = false
        candidateScrollView.isHidden = true
        view.addSubview(candidateScrollView)

        let swipeLeft = UISwipeGestureRecognizer(target: self, action: #selector(candidateBarSwiped(_:)))
        swipeLeft.direction = .left
        swipeLeft.cancelsTouchesInView = false
        swipeLeft.delegate = self
        candidateScrollView.addGestureRecognizer(swipeLeft)

        candidateStackView.axis = .horizontal
        candidateStackView.alignment = .center
        candidateStackView.spacing = 10
        candidateStackView.translatesAutoresizingMaskIntoConstraints = false
        candidateScrollView.addSubview(candidateStackView)

        expandCandidatesButton.setTitle("⌃", for: .normal)
        expandCandidatesButton.titleLabel?.font = .boldSystemFont(ofSize: 16)
        expandCandidatesButton.addTarget(self, action: #selector(expandCandidatesTapped), for: .touchUpInside)
        expandCandidatesButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(expandCandidatesButton)

        aiButton.setTitle("AI", for: .normal)
        aiButton.titleLabel?.font = .boldSystemFont(ofSize: 13)
        aiButton.addTarget(self, action: #selector(aiButtonTapped), for: .touchUpInside)
        aiButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(aiButton)

        keysContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keysContainer)

        NSLayoutConstraint.activate([
            suggestionLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            suggestionLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            suggestionLabel.trailingAnchor.constraint(equalTo: aiButton.leadingAnchor, constant: -4),
            suggestionLabel.heightAnchor.constraint(equalToConstant: 26),

            candidateScrollView.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            candidateScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            candidateScrollView.trailingAnchor.constraint(equalTo: expandCandidatesButton.leadingAnchor, constant: -4),
            candidateScrollView.heightAnchor.constraint(equalToConstant: 26),

            expandCandidatesButton.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            expandCandidatesButton.trailingAnchor.constraint(equalTo: aiButton.leadingAnchor, constant: -4),
            expandCandidatesButton.widthAnchor.constraint(equalToConstant: 26),
            expandCandidatesButton.heightAnchor.constraint(equalToConstant: 26),

            aiButton.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            aiButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            aiButton.widthAnchor.constraint(equalToConstant: 40),
            aiButton.heightAnchor.constraint(equalToConstant: 26),

            keysContainer.topAnchor.constraint(equalTo: view.topAnchor, constant: 38),
            keysContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
            keysContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
            keysContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8)
        ])
    }

    private func buildKeys() {
        keysContainer.subviews.forEach { $0.removeFromSuperview() }
        letterButtons.removeAll()
        keyTouchStates.removeAll()

        let rows = [
            ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
            ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
            ["shift", "z", "x", "c", "v", "b", "n", "m", "delete"],
            ["globe", "space", "return"]
        ]
        let spacing = layoutState.rowSpacing(compact: isCompactKeyboard)

        if layoutState.mode == .split {
            let host = UIStackView()
            host.axis = .horizontal
            host.distribution = .fillEqually
            host.spacing = 16
            host.translatesAutoresizingMaskIntoConstraints = false
            keysContainer.addSubview(host)

            let left = UIStackView()
            left.axis = .vertical
            left.distribution = .fillEqually
            left.spacing = spacing
            let right = UIStackView()
            right.axis = .vertical
            right.distribution = .fillEqually
            right.spacing = spacing
            for row in rows {
                let half = row.count / 2
                addRow(Array(row[0..<half]), to: left)
                addRow(Array(row[half...]), to: right)
            }
            host.addArrangedSubview(left)
            host.addArrangedSubview(right)
            NSLayoutConstraint.activate([
                host.topAnchor.constraint(equalTo: keysContainer.topAnchor),
                host.leadingAnchor.constraint(equalTo: keysContainer.leadingAnchor),
                host.trailingAnchor.constraint(equalTo: keysContainer.trailingAnchor),
                host.bottomAnchor.constraint(equalTo: keysContainer.bottomAnchor)
            ])
        } else {
            let outerStack = UIStackView()
            outerStack.axis = .vertical
            outerStack.distribution = .fillEqually
            outerStack.spacing = spacing
            outerStack.translatesAutoresizingMaskIntoConstraints = false
            keysContainer.addSubview(outerStack)
            rows.forEach { addRow($0, to: outerStack) }
            NSLayoutConstraint.activate([
                outerStack.topAnchor.constraint(equalTo: keysContainer.topAnchor),
                outerStack.leadingAnchor.constraint(equalTo: keysContainer.leadingAnchor),
                outerStack.trailingAnchor.constraint(equalTo: keysContainer.trailingAnchor),
                outerStack.bottomAnchor.constraint(equalTo: keysContainer.bottomAnchor)
            ])
        }
        updateLetterAlpha()
    }

    private func addRow(_ keys: [String], to stack: UIStackView) {
        let rowStack = UIStackView()
        rowStack.axis = .horizontal
        rowStack.distribution = .fillEqually
        rowStack.spacing = 4
        stack.addArrangedSubview(rowStack)

        for key in keys {
            let button = makeKey(title: displayTitle(for: key))
            button.accessibilityIdentifier = key

            // 主键手势：按下即开始跟踪，按真实触点映射热区（含动态热区扩展）。
            let tracker = UILongPressGestureRecognizer(target: self, action: #selector(keyTouch(_:)))
            tracker.minimumPressDuration = 0
            tracker.allowableMovement = 1_000
            tracker.cancelsTouchesInView = false
            tracker.delegate = self
            button.addGestureRecognizer(tracker)

            switch key {
            case "shift", "globe", "delete", "space":
                let longPress = UILongPressGestureRecognizer(target: self, action: longPressSelector(for: key))
                longPress.minimumPressDuration = configuration.gesture.longPressThreshold
                longPress.cancelsTouchesInView = false
                longPress.delegate = self
                button.addGestureRecognizer(longPress)
            default:
                let longPress = UILongPressGestureRecognizer(target: self, action: #selector(keyLongPressed(_:)))
                longPress.minimumPressDuration = configuration.gesture.longPressThreshold
                longPress.cancelsTouchesInView = false
                longPress.delegate = self
                button.addGestureRecognizer(longPress)
                letterButtons.append(button)
            }

            if key == "delete" {
                let swipe = UISwipeGestureRecognizer(target: self, action: #selector(deleteSwiped(_:)))
                swipe.direction = .left
                swipe.cancelsTouchesInView = false
                swipe.delegate = self
                button.addGestureRecognizer(swipe)
            }
            rowStack.addArrangedSubview(button)
        }
    }

    private func longPressSelector(for key: String) -> Selector {
        switch key {
        case "shift": return #selector(shiftLongPressed(_:))
        case "globe": return #selector(globeLongPressed(_:))
        case "delete": return #selector(deleteLongPressed(_:))
        case "space": return #selector(spaceLongPressed(_:))
        default: return #selector(keyLongPressed(_:))
        }
    }

    private func makeKey(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(
            ofSize: layoutState.keyFontSize(compact: isCompactKeyboard),
            weight: .medium
        )
        button.backgroundColor = .systemBackground
        button.layer.cornerRadius = layoutState.keyCornerRadius(compact: isCompactKeyboard)
        if !isCompactKeyboard, view.bounds.height > 0 {
            let available = max(0, (view.bounds.height - 46) / 4)
            let target = layoutState.touchTargetHeight(availableHeight: available)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: target).isActive = true
        }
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

    private func buildTrackpad() {
        trackpadView.translatesAutoresizingMaskIntoConstraints = false
        trackpadView.backgroundColor = UIColor.systemGray4.withAlphaComponent(0.85)
        trackpadView.isHidden = true
        view.addSubview(trackpadView)

        trackpadLabel.translatesAutoresizingMaskIntoConstraints = false
        trackpadLabel.text = "触控板模式 · 滑动移动光标"
        trackpadLabel.font = .systemFont(ofSize: 14)
        trackpadLabel.textColor = .secondaryLabel
        trackpadLabel.textAlignment = .center
        trackpadView.addSubview(trackpadLabel)

        floatingAIToolbar.translatesAutoresizingMaskIntoConstraints = false
        floatingAIToolbar.backgroundColor = UIColor.systemBackground.withAlphaComponent(0.96)
        floatingAIToolbar.layer.cornerRadius = 12
        floatingAIToolbar.isHidden = true
        view.addSubview(floatingAIToolbar)

        let toolbarStack = UIStackView()
        toolbarStack.axis = .horizontal
        toolbarStack.distribution = .fillEqually
        toolbarStack.spacing = 4
        toolbarStack.translatesAutoresizingMaskIntoConstraints = false
        floatingAIToolbar.addSubview(toolbarStack)

        for (index, action) in toolbarActions.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(action.title, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
            button.tag = index
            button.addTarget(self, action: #selector(toolbarTapped(_:)), for: .touchUpInside)
            toolbarStack.addArrangedSubview(button)
            toolbarButtons.append(button)
        }

        for _ in 0..<2 {
            let handle = UIView()
            handle.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.55)
            handle.layer.cornerRadius = 4
            handle.isHidden = true
            handle.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(handle)
            selectionHandles.append(handle)
        }

        NSLayoutConstraint.activate([
            trackpadView.topAnchor.constraint(equalTo: keysContainer.topAnchor),
            trackpadView.leadingAnchor.constraint(equalTo: keysContainer.leadingAnchor),
            trackpadView.trailingAnchor.constraint(equalTo: keysContainer.trailingAnchor),
            trackpadView.bottomAnchor.constraint(equalTo: keysContainer.bottomAnchor),

            trackpadLabel.centerXAnchor.constraint(equalTo: trackpadView.centerXAnchor),
            trackpadLabel.centerYAnchor.constraint(equalTo: trackpadView.centerYAnchor),

            floatingAIToolbar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            floatingAIToolbar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            floatingAIToolbar.bottomAnchor.constraint(equalTo: keysContainer.topAnchor, constant: -4),
            floatingAIToolbar.heightAnchor.constraint(equalToConstant: 40),

            toolbarStack.topAnchor.constraint(equalTo: floatingAIToolbar.topAnchor),
            toolbarStack.leadingAnchor.constraint(equalTo: floatingAIToolbar.leadingAnchor, constant: 6),
            toolbarStack.trailingAnchor.constraint(equalTo: floatingAIToolbar.trailingAnchor, constant: -6),
            toolbarStack.bottomAnchor.constraint(equalTo: floatingAIToolbar.bottomAnchor)
        ])

        if selectionHandles.count == 2 {
            NSLayoutConstraint.activate([
                selectionHandles[0].leadingAnchor.constraint(equalTo: trackpadView.leadingAnchor, constant: 16),
                selectionHandles[0].centerYAnchor.constraint(equalTo: trackpadView.centerYAnchor),
                selectionHandles[0].widthAnchor.constraint(equalToConstant: 8),
                selectionHandles[0].heightAnchor.constraint(equalToConstant: 44),

                selectionHandles[1].trailingAnchor.constraint(equalTo: trackpadView.trailingAnchor, constant: -16),
                selectionHandles[1].centerYAnchor.constraint(equalTo: trackpadView.centerYAnchor),
                selectionHandles[1].widthAnchor.constraint(equalToConstant: 8),
                selectionHandles[1].heightAnchor.constraint(equalToConstant: 44)
            ])
        }
    }

    private func buildPanels() {
        candidateOverlay.delegate = self
        actionPanel.delegate = self
    }

    private func buildTrackpadGestures() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(trackpadPanned(_:)))
        pan.cancelsTouchesInView = false
        trackpadView.addGestureRecognizer(pan)

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(trackpadTapped))
        singleTap.numberOfTapsRequired = 1
        singleTap.cancelsTouchesInView = false
        trackpadView.addGestureRecognizer(singleTap)

        let twoFingerTap = UITapGestureRecognizer(target: self, action: #selector(trackpadTwoFingerTapped))
        twoFingerTap.numberOfTapsRequired = 1
        twoFingerTap.numberOfTouchesRequired = 2
        twoFingerTap.cancelsTouchesInView = false
        trackpadView.addGestureRecognizer(twoFingerTap)

        let twoFingerKeys = UITapGestureRecognizer(target: self, action: #selector(twoFingerEntered))
        twoFingerKeys.numberOfTouchesRequired = 2
        twoFingerKeys.cancelsTouchesInView = false
        twoFingerKeys.delegate = self
        keysContainer.addGestureRecognizer(twoFingerKeys)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(layoutPinched(_:)))
        pinch.cancelsTouchesInView = false
        pinch.delegate = self
        view.addGestureRecognizer(pinch)

        let layoutPan = UIPanGestureRecognizer(target: self, action: #selector(layoutPanned(_:)))
        layoutPan.minimumNumberOfTouches = 2
        layoutPan.maximumNumberOfTouches = 2
        layoutPan.cancelsTouchesInView = false
        layoutPan.delegate = self
        view.addGestureRecognizer(layoutPan)

        // Z6 边缘手势：在键盘视图可触及的左右边缘做 AI 唤出与光标移动。
        for edge in [UIRectEdge.left, .right] {
            let edgePan = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(edgePanned(_:)))
            edgePan.edges = edge
            edgePan.cancelsTouchesInView = false
            edgePan.delegate = self
            view.addGestureRecognizer(edgePan)
        }
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    /// 单手/悬浮/分体布局：缩放、位移与圆角；紧凑键盘保持原有紧凑排布。
    private func applyLayoutState() {
        guard view.bounds.width > 0 else { return }
        let inset = layoutState.horizontalInset(width: view.bounds.width)
        keysContainer.transform = .identity
        keysContainer.layer.cornerRadius = layoutState.mode == .floating ? 16 : 0
        keysContainer.layer.shadowOpacity = layoutState.mode == .floating ? 0.25 : 0
        keysContainer.layer.shadowRadius = layoutState.mode == .floating ? 10 : 0

        switch layoutState.mode {
        case .oneHandedLeft:
            keysContainer.transform = CGAffineTransform(translationX: -view.bounds.width * 0.10 + inset, y: 0)
                .scaledBy(x: 0.88, y: 1)
        case .oneHandedRight:
            keysContainer.transform = CGAffineTransform(translationX: view.bounds.width * 0.10 - inset, y: 0)
                .scaledBy(x: 0.88, y: 1)
        case .floating:
            keysContainer.transform = CGAffineTransform(
                translationX: layoutState.floatingOffset.x,
                y: layoutState.floatingOffset.y
            ).scaledBy(x: 0.9, y: 0.9)
        case .regular, .split:
            break
        }
        keysContainer.transform = keysContainer.transform.scaledBy(x: layoutState.scale, y: layoutState.scale)
    }

    // MARK: - Candidate bar

    private func renderCandidates() {
        candidateButtons.forEach { $0.removeFromSuperview() }
        candidateButtons = currentCandidates.enumerated().map { index, candidate in
            let button = UIButton(type: .system)
            button.setTitle(candidate, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 14, weight: index == 0 ? .semibold : .regular)
            button.setTitleColor(index == 0 ? .label : .secondaryLabel, for: .normal)
            button.tag = index
            button.addTarget(self, action: #selector(candidateTapped(_:)), for: .touchUpInside)

            let longPress = UILongPressGestureRecognizer(target: self, action: #selector(candidateLongPressed(_:)))
            longPress.minimumPressDuration = 0.5
            longPress.cancelsTouchesInView = false
            longPress.delegate = self
            button.addGestureRecognizer(longPress)

            candidateStackView.addArrangedSubview(button)
            return button
        }
        suggestionLabel.isHidden = true
        candidateScrollView.isHidden = false
        expandCandidatesButton.isHidden = false
        candidateScrollView.contentOffset = .zero
    }

    private func phraseSuggestions(for text: String) -> [String] {
        phraseSuggestions(for: text, sceneText: currentSceneText)
    }

    /// 按文本场景限定短语组；场景组没有启用短语时回退到“默认”组。
    private func phraseSuggestions(for text: String, sceneText: String) -> [String] {
        let prefix = configuration.phrasePrefix
        if !prefix.isEmpty, !text.hasPrefix(prefix) { return [] }
        let keywordPrefix = prefix.isEmpty ? text : String(text.dropFirst(prefix.count))
        let matches: (String) -> [String] = { group in
            self.configuration.phrases
                .filter {
                    $0.isEnabled && $0.expansionMode == .immediate
                        && $0.group == group && $0.keyword.hasPrefix(keywordPrefix)
                }
                .map { $0.expansion }
        }
        let sceneMatches = matches(sceneEngine.phraseGroup(forText: sceneText))
        return sceneMatches.isEmpty ? matches("默认") : sceneMatches
    }

    private func dedupe(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }

    private func updateSuggestions() {
        let text = composition.text
        guard !text.isEmpty else {
            showStatus(defaultHint)
            return
        }
        let merged = dedupe(phraseSuggestions(for: text) + pinyinEngine.candidates(for: text))
        guard !merged.isEmpty else {
            showStatus("继续输入，或按换行上屏")
            return
        }
        currentCandidates = Array(merged.prefix(8))
        if allCandidates.isEmpty { allCandidates = merged }
        renderCandidates()
        refreshPersonalizedCandidates(for: text)
    }

    /// 个人词频 + 上下文重排；云词库在后台并入，失败或超时不影响已有候选。
    private func refreshPersonalizedCandidates(for text: String) {
        let preceding = textDocumentProxy.documentContextBeforeInput ?? ""
        let sceneText = currentSceneText
        Task { [weak self] in
            guard let self else { return }
            let frequency = await self.userDictionaryStore.frequencyMap(for: text)
            let context = PinyinContext(precedingText: preceding, appIdentifier: nil)
            let ranked = self.pinyinEngine.candidates(for: text, context: context, userDictionary: frequency)
            var merged = self.dedupe(self.phraseSuggestions(for: text, sceneText: sceneText) + ranked)

            if self.configuration.cloudDictionary.enabled,
               self.hasFullAccessCached,
               let endpoint = self.configuration.cloudDictionary.endpointURL,
               !endpoint.isEmpty {
                let cloud = await self.cloudDictionaryClient?.candidates(for: text) ?? []
                merged = self.dedupe(merged + cloud)
            }

            DispatchQueue.main.async { [weak self] in
                guard let self, self.composition.text == text, !merged.isEmpty else { return }
                self.allCandidates = merged
                self.currentCandidates = Array(merged.prefix(8))
                self.renderCandidates()
            }
        }
    }

    @objc private func candidateTapped(_ button: UIButton) {
        guard currentCandidates.indices.contains(button.tag) else { return }
        insertCandidate(currentCandidates[button.tag])
    }

    @objc private func candidateLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began,
              let button = recognizer.view as? UIButton,
              currentCandidates.indices.contains(button.tag) else { return }
        showAIActions(for: currentCandidates[button.tag], usesSelection: false)
    }

    @objc private func candidateBarSwiped(_ recognizer: UISwipeGestureRecognizer) {
        guard recognizer.direction == .left else { return }
        showFullCandidates()
    }

    @objc private func expandCandidatesTapped() {
        showFullCandidates()
    }

    private func showFullCandidates() {
        guard !allCandidates.isEmpty else { return }
        candidateOverlay.present(in: view, candidates: allCandidates, source: composition.text)
    }

    public func candidateOverlay(_ overlay: CandidateOverlayView, didSelect candidate: String) {
        overlay.dismiss()
        insertCandidate(candidate)
    }

    public func candidateOverlay(
        _ overlay: CandidateOverlayView,
        didLongPress candidate: String,
        from button: UIButton
    ) {
        overlay.dismiss()
        showAIActions(for: candidate, usesSelection: false)
    }

    public func candidateOverlayDidDismiss(_ overlay: CandidateOverlayView) {
        overlay.dismiss()
    }

    private func insertCandidate(_ candidate: String) {
        let pinyin = composition.text
        let isSensitive = statisticsSensitive
        let parts = candidate.split(separator: "{cursor}", omittingEmptySubsequences: false).map(String.init)
        let insertedText = parts.joined()
        textDocumentProxy.insertText(insertedText)
        if parts.count > 1 {
            let trailing = parts.dropFirst().joined().count
            textDocumentProxy.adjustTextPosition(byCharacterOffset: -trailing)
        }
        Task {
            await EfficiencyStatsStore.shared.recordCommit(
                characterCount: insertedText.count,
                category: .plain,
                isSensitive: isSensitive
            )
        }
        composition.clear()
        if configuration.userDictionary.learningEnabled {
            Task { await self.userDictionaryStore.recordSelection(pinyin: pinyin, candidate: candidate) }
        }
        updateSuggestions()
    }

    private func insertExpansion(_ result: ExpansionResult) {
        let isSensitive = statisticsSensitive
        textDocumentProxy.insertText(result.text)
        if let offset = result.cursorOffset {
            let trailing = max(0, result.text.count - offset)
            if trailing > 0 { textDocumentProxy.adjustTextPosition(byCharacterOffset: -trailing) }
        }
        Task {
            await EfficiencyStatsStore.shared.recordCommit(
                characterCount: result.text.count,
                category: .phrase,
                phraseKeyword: isSensitive ? nil : result.matchedKeyword,
                isSensitive: isSensitive
            )
        }
        composition.clear()
        updateSuggestions()
    }

    // MARK: - Key gestures

    /// 将按键视图内的触点换算为 HotzoneLayout 使用的归一化坐标。
    /// 候选栏热区占据 y < 0.08，按键区从 0.085 开始映射到 0.76，避免字母上半排被判为候选栏。
    private func zone(at pointInKeys: CGPoint) -> HotZone? {
        guard keysContainer.bounds.width > 0, keysContainer.bounds.height > 0 else { return nil }
        let x = min(1, max(0, pointInKeys.x / keysContainer.bounds.width))
        let fraction = min(1, max(0, pointInKeys.y / keysContainer.bounds.height))
        return hotzoneEngine.zone(at: Point(x: x, y: 0.085 + fraction * 0.675))
    }

    @objc private func keyTouch(_ recognizer: UILongPressGestureRecognizer) {
        guard let button = recognizer.view as? UIButton,
              let key = button.accessibilityIdentifier else { return }
        let identifier = ObjectIdentifier(recognizer)
        let point = recognizer.location(in: keysContainer)

        switch recognizer.state {
        case .began:
            let resolved = zone(at: point)
            keyTouchStates[identifier] = KeyTouchState(
                startPoint: point,
                lastPoint: point,
                startTime: Date().timeIntervalSince1970,
                zone: resolved ?? .letter(key),
                lastQuickPathZone: nil
            )
            playHaptic(.selection)
            showKeyPopup(for: button)

        case .changed:
            guard var state = keyTouchStates[identifier] else { return }
            let current = zone(at: point) ?? state.zone
            let distance = hypot(point.x - state.startPoint.x, point.y - state.startPoint.y)

            if variantPicker != nil {
                updateVariantSelection(at: point)
            } else if configuration.gesture.quickPathEnabled,
                      distance > 20,
                      !isTrackpad,
                      case .letter(let letter) = current,
                      current != state.lastQuickPathZone {
                composition.append(letter)
                state.lastQuickPathZone = current
                playHaptic(.impact)
                dismissKeyPopup()
                runScriptsIfNeeded()
                updateSuggestions()
            }
            if isTrackpad || isSelection {
                textDocumentProxy.adjustTextPosition(
                    byCharacterOffset: Int((point.x - state.lastPoint.x) / 18)
                )
            }
            state.lastPoint = point
            keyTouchStates[identifier] = state

        case .ended:
            guard let state = keyTouchStates.removeValue(forKey: identifier) else { return }
            dismissKeyPopup()
            stopDeleteTimer()
            let distance = hypot(point.x - state.startPoint.x, point.y - state.startPoint.y)
            let elapsed = Date().timeIntervalSince1970 - state.startTime
            if variantPicker != nil {
                commitVariantSelection()
            } else if distance < 24 && elapsed < configuration.gesture.longPressThreshold {
                pendingTapZone = state.zone
                keyTapped(button)
            }

        case .cancelled, .failed:
            keyTouchStates[identifier] = nil
            dismissKeyPopup()
            stopDeleteTimer()
            dismissVariantPicker()

        case .possible:
            break

        @unknown default:
            break
        }
    }

    /// 保留原有 @objc 选择器，按键仍走真实触点解析出的热区。
    @objc private func keyTapped(_ button: UIButton) {
        guard let key = button.accessibilityIdentifier else {
            pendingTapZone = nil
            return
        }
        let centerInKeys = button.superview.map { keysContainer.convert(button.center, from: $0) } ?? button.center
        let resolved = pendingTapZone ?? zone(at: centerInKeys) ?? .letter(key)
        pendingTapZone = nil
        handleTap(key: key, zone: resolved)
    }

    private func handleTap(key: String, zone: HotZone) {
        if key == "return" {
            handleReturnTap()
            return
        }
        if key == "globe" {
            showGlobeMenu()
            return
        }
        if key == "space" {
            handleSpaceTap()
            return
        }
        let action = hotzoneEngine.action(for: zone, event: .tap(key: key), gesture: &gestureMachine)
        apply(action)
    }

    @objc private func keyLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began,
              let button = recognizer.view as? UIButton,
              let key = button.accessibilityIdentifier else { return }
        let action = hotzoneEngine.action(
            for: .letter(key),
            event: .longPress(key: key),
            elapsed: configuration.gesture.longPressThreshold,
            gesture: &gestureMachine
        )
        apply(action)
        if variantPicker == nil { showVariantPicker(for: key, from: button) }
    }

    @objc private func spaceLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        enterTrackpad()
    }

    @objc private func shiftLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        showTonePanel()
    }

    @objc private func globeLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        showGlobeMenu()
    }

    @objc private func deleteLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began: startDeleteTimer()
        case .ended, .cancelled, .failed: stopDeleteTimer()
        default: break
        }
    }

    @objc private func deleteSwiped(_ recognizer: UISwipeGestureRecognizer) {
        guard recognizer.direction == .left else { return }
        let action = hotzoneEngine.action(
            for: .delete,
            event: .swipe(key: "delete", direction: .left),
            gesture: &gestureMachine
        )
        apply(action)
    }

    private func startDeleteTimer() {
        stopDeleteTimer()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.composition.text.isEmpty {
                self.textDocumentProxy.deleteBackward()
            } else {
                self.composition.deleteBackward()
            }
            self.updateSuggestions()
        }
    }

    private func stopDeleteTimer() {
        deleteTimer?.invalidate()
        deleteTimer = nil
    }

    // MARK: - Composition / phrases / scripts

    private func handleSpaceTap() {
        let now = Date().timeIntervalSince1970
        if now - lastSpaceTap < 0.3 {
            lastSpaceTap = 0
            composition.clear()
            textDocumentProxy.insertText(". ")
            updateSuggestions()
            return
        }
        lastSpaceTap = now

        // afterDelimiter 词条：命中即上屏，未命中时丢弃本地副本，保留原缓冲。
        var buffer = composition
        if let expansion = buffer.commitOrAppend(delimiter: " ") {
            composition = buffer
            insertExpansion(expansion)
            return
        }
        if !composition.text.isEmpty, let candidate = currentCandidates.first {
            insertCandidate(candidate)
            return
        }
        textDocumentProxy.insertText(" ")
    }

    private func handleReturnTap() {
        var buffer = composition
        if let expansion = buffer.commitOrAppend(delimiter: "\n") {
            composition = buffer
            insertExpansion(expansion)
            return
        }
        if !composition.text.isEmpty, let candidate = currentCandidates.first {
            insertCandidate(candidate)
        }
        textDocumentProxy.insertText("\n")
    }

    private func runScriptsIfNeeded() {
        guard !isRunningScript else { return }
        let text = composition.text
        guard !text.isEmpty else { return }
        guard let script = configuration.scripts.first(where: {
            $0.isEnabled && !$0.trigger.isEmpty && text.hasSuffix($0.trigger)
        }) else { return }

        isRunningScript = true
        composition.clear()
        let sceneIdentifier = currentSceneIdentifier
        let context = AIContext(
            text: text,
            selection: isSelection ? text : nil,
            appIdentifier: sceneIdentifier,
            tone: explicitTone ?? configuration.ai.tone
        )
        Task { [weak self] in
            guard let self else { return }
            do {
                let results = try await self.scriptEngine.run(script, context: context, aiService: self.aiService)
                DispatchQueue.main.async { self.applyScriptResults(results, sourceText: text) }
            } catch {
                do {
                    let fallback = AIServiceFactory.makeFallbackService(configuration: self.configuration.ai)
                    let results = try await self.scriptEngine.run(script, context: context, aiService: fallback)
                    DispatchQueue.main.async { self.applyScriptResults(results, sourceText: text) }
                } catch {
                    DispatchQueue.main.async {
                        self.isRunningScript = false
                        self.showStatus("脚本执行失败")
                    }
                }
            }
        }
    }

    private func applyScriptResults(_ results: [ScriptResult], sourceText: String) {
        for result in results {
            if result.isNextField { textDocumentProxy.insertText("\n") }
            if result.isCopy { UIPasteboard.general.string = result.text.isEmpty ? sourceText : result.text }
            if result.isClearContext { clearSessionContext() }
            if !result.text.isEmpty && (result.actionHints.isEmpty || result.actionHints.contains(.insert)) {
                textDocumentProxy.insertText(result.text)
            }
        }
        isRunningScript = false
        updateSuggestions()
    }

    private func apply(_ action: GestureAction) {
        switch action {
        case .input(let string):
            composition.append(string)
        case .deleteBackward:
            if composition.text.isEmpty {
                textDocumentProxy.deleteBackward()
            } else {
                composition.deleteBackward()
            }
        case .clearComposition:
            composition.clear()
        case .uppercaseNext:
            isShifted = true
            refreshKeyTitles()
        case .capsLock:
            isShifted.toggle()
            refreshKeyTitles()
        case .variantPanel(let key):
            if let button = letterButtons.first(where: { $0.accessibilityIdentifier == key }) {
                showVariantPicker(for: key, from: button)
            }
        case .trackpad:
            enterTrackpad()
        case .selection:
            enterSelection()
        case .aiPanel:
            openAIPanelFromSelection()
        case .cursorMove(let dx, _):
            textDocumentProxy.adjustTextPosition(byCharacterOffset: Int(dx / 18))
        case .none:
            break
        }
        if let expansion = composition.commit() { insertExpansion(expansion) }
        runScriptsIfNeeded()
        updateSuggestions()
    }

    // MARK: - AI entries

    /// iOS 键盘扩展无法直接读取宿主 App 的 bundle identifier，改用宿主上下文文本识别场景。
    private var currentSceneText: String { hostContextText() }

    /// 仅作为 AIContext 的场景标识；隐私检测与拼音上下文仍固定传 nil。
    private var currentSceneIdentifier: String? {
        TextSceneDetector.detect(in: currentSceneText)?.rawValue
    }

    private var allowedAICommands: [String] {
        sceneEngine.allowedAICommands(forText: currentSceneText)
    }

    private func filteredPanelActions(_ actions: [KeyboardPanelAction]) -> [KeyboardPanelAction] {
        KeyboardPanelAction.filteredForScene(actions, allowedAICommands: allowedAICommands)
    }

    /// 悬浮工具栏与面板共用同一份场景过滤规则，非 AI 动作（如重新生成）始终保留。
    private func updateToolbarActions() {
        let visible = filteredPanelActions(toolbarActions)
        for (index, button) in toolbarButtons.enumerated() {
            guard toolbarActions.indices.contains(index) else { continue }
            button.isHidden = !visible.contains(toolbarActions[index])
        }
    }

    @objc private func aiButtonTapped() {
        openAIPanelFromSelection()
    }

    @objc private func toolbarTapped(_ button: UIButton) {
        guard toolbarActions.indices.contains(button.tag) else { return }
        handleAISourceAction(toolbarActions[button.tag], text: selectedSourceText(), usesSelection: isSelection)
        actionPanel.dismiss()
    }

    private func selectedSourceText() -> String {
        if isSelection, let selected = textDocumentProxy.selectedText, !selected.isEmpty { return selected }
        return composition.text
    }

    private func openAIPanelFromSelection() {
        let source = selectedSourceText()
        guard !source.isEmpty else {
            showStatus("没有可处理的文本")
            return
        }
        actionPanel.dismiss()
        showAIActions(for: source, usesSelection: isSelection)
    }

    /// AI 只作为显式入口：不进入候选数组，也不占用默认候选槽位。
    private func showAIActions(for source: String, usesSelection: Bool) {
        let allowed = allowedAICommands
        let actions = KeyboardPanelAction.filteredForScene(
            [.polish, .translate, .reply, .copy, .regenerate],
            allowedAICommands: allowed
        )
        let hasShortcut = actions.contains { KeyboardPanelAction.aiShortcutActions.contains($0) }
        let sceneHint = !allowed.isEmpty && !hasShortcut ? "当前场景未配置快捷 AI 命令" : nil
        let baseTitle = aiControlsEnabled ? "AI · 选择操作" : localModeMessage
        presentPanel(
            actions: actions,
            title: [baseTitle, sceneHint].compactMap { $0 }.joined(separator: " · "),
            result: nil,
            enabled: aiControlsEnabled,
            purpose: .aiSource(source, usesSelection)
        )
        if !aiControlsEnabled { showStatus(localModeMessage) }
    }

    private func presentPanel(
        actions: [KeyboardPanelAction],
        title: String,
        result: String?,
        enabled: Bool,
        purpose: PanelPurpose
    ) {
        panelPurpose = purpose
        panelGeneration &+= 1
        actionPanel.present(in: view, actions: actions, title: title, result: result, enabled: enabled)
    }

    public func actionPanel(_ panel: AIActionPanelView, didSelect action: KeyboardPanelAction) {
        let generation = panelGeneration
        switch panelPurpose {
        case .tone:
            applyTone(action)
        case .globe:
            handleGlobeAction(action)
        case .aiSource(let text, let usesSelection):
            handleAISourceAction(action, text: text, usesSelection: usesSelection)
        case .aiResult:
            handleAIResultAction(action)
        }
        // 菜单项若打开了子面板（如 AI/语气），不要把它一起关掉。
        if panelGeneration == generation { panel.dismiss() }
    }

    private func handleAISourceAction(_ action: KeyboardPanelAction, text: String, usesSelection: Bool) {
        switch action {
        case .polish:
            runAI(command: .polish(text, tone: explicitTone), sourceText: text, usesSelection: usesSelection)
        case .translate:
            runAI(command: .translate(text), sourceText: text, usesSelection: usesSelection)
        case .reply:
            runAI(
                command: .reply(text, tone: explicitTone ?? .concise),
                sourceText: text,
                usesSelection: usesSelection
            )
        case .copy:
            UIPasteboard.general.string = text
            showStatus("已复制")
        case .regenerate:
            if let request = lastAIRequest {
                runAI(
                    command: request.command,
                    sourceText: request.sourceText,
                    usesSelection: request.usesSelection,
                    selection: request.selection
                )
            } else {
                runAI(command: .polish(text, tone: explicitTone), sourceText: text, usesSelection: usesSelection)
            }
        case .nextField:
            textDocumentProxy.insertText("\n")
        case .clearContext:
            clearSessionContext()
        default:
            break
        }
    }

    private func handleAIResultAction(_ action: KeyboardPanelAction) {
        guard let result = lastAIResult, let request = lastAIRequest else {
            showStatus("暂无 AI 结果")
            return
        }
        let commandName = request.command.caseName
        let estimatedSeconds = request.command.estimatedSavedSeconds
        let insertedCharacters = result.text.count
        let recordAppliedAI: () -> Void = {
            Task {
                await EfficiencyStatsStore.shared.recordCommit(characterCount: insertedCharacters, category: .ai)
                await EfficiencyStatsStore.shared.recordAIUsage(
                    command: commandName,
                    estimatedSavedSeconds: estimatedSeconds,
                    applied: true,
                    usedFallback: false
                )
            }
        }
        switch action {
        case .insert:
            textDocumentProxy.insertText(result.text)
            composition.clear()
            recordAppliedAI()
        case .replaceSelection:
            replaceText(request.sourceText, with: result.text, usesSelection: request.usesSelection)
            recordAppliedAI()
        case .copy:
            UIPasteboard.general.string = result.text
            showStatus("已复制 AI 结果")
        case .regenerate:
            runAI(
                command: request.command,
                sourceText: request.sourceText,
                usesSelection: request.usesSelection,
                selection: request.selection
            )
        case .tabEdit:
            exitSelection()
            exitTrackpad()
            showStatus("已返回编辑态")
        case .cancel:
            showStatus("已取消 AI 结果")
        case .nextField:
            textDocumentProxy.insertText("\n")
        case .clearContext:
            clearSessionContext()
        default:
            break
        }
    }

    private func runAI(
        command: AICommand,
        sourceText: String,
        usesSelection: Bool,
        selection: String? = nil
    ) {
        guard aiControlsEnabled else {
            showStatus(localModeMessage)
            return
        }
        let sceneText = currentSceneText
        let sceneIdentifier = currentSceneIdentifier
        // 隐私字段检测继续固定传 nil，场景识别不参与隐私判定。
        let detected = FieldTypeDetector.detect(text: hostContextText(), appIdentifier: nil)
        let manualFieldType = configuration.privacy.privacyModeEnabled ? "password" : nil
        let decision = privacyGuard.canUseCloud(
            text: sourceText,
            fieldType: manualFieldType,
            detectedFieldType: detected
        )
        guard decision.allowed else {
            Task { await EfficiencyStatsStore.shared.recordBlocked() }
            showStatus("隐私拦截：\(decision.blockedCategory?.rawValue ?? "敏感内容")")
            return
        }

        let request = PendingAIRequest(
            command: command,
            sourceText: sourceText,
            usesSelection: usesSelection,
            selection: selection ?? (usesSelection ? sourceText : nil)
        )
        lastAIRequest = request
        isRunningAI = true
        showStatus("AI 处理中…")

        Task { [weak self] in
            guard let self else { return }
            var context = AIContext(
                text: sourceText,
                selection: request.selection,
                appIdentifier: sceneIdentifier,
                tone: self.explicitTone ?? self.configuration.ai.tone
            )
            if self.configuration.privacy.redactBeforeSend {
                context.text = Redactor.redact(context.text)
                context.selection = context.selection.map(Redactor.redact)
            }
            if self.configuration.privacy.sessionContextEnabled {
                context.text = await self.sessionContextStore.apply(to: context.text)
            }
            let prepared = self.sceneEngine.apply(
                to: self.redactedCommand(command),
                context: context,
                text: sceneText
            )

            do {
                let result: AIResult
                do {
                    result = try await self.aiService.run(prepared.command, context: prepared.context)
                } catch {
                    guard self.configuration.ai.localFallbackEnabled else { throw error }
                    let fallback = AIServiceFactory.makeFallbackService(configuration: self.configuration.ai)
                    result = try await fallback.run(prepared.command, context: prepared.context)
                }
                DispatchQueue.main.async {
                    self.isRunningAI = false
                    self.presentAIResult(result)
                }
            } catch {
                DispatchQueue.main.async {
                    self.isRunningAI = false
                    self.showStatus("AI 请求失败，已保留原文")
                }
            }
        }
    }

    private func redactedCommand(_ command: AICommand) -> AICommand {
        guard configuration.privacy.redactBeforeSend else { return command }
        switch command {
        case .translate(let text): return .translate(Redactor.redact(text))
        case .polish(let text, let tone): return .polish(Redactor.redact(text), tone: tone)
        case .reply(let text, let tone): return .reply(Redactor.redact(text), tone: tone)
        case .summarize(let text): return .summarize(Redactor.redact(text))
        case .code(let text): return .code(Redactor.redact(text))
        case .ask(let text, let tone): return .ask(Redactor.redact(text), tone: tone)
        case .continue(let text, let tone): return .continue(Redactor.redact(text), tone: tone)
        case .research(let text, let tone): return .research(Redactor.redact(text), tone: tone)
        }
    }

    private func presentAIResult(_ result: AIResult) {
        lastAIResult = result
        let suggestions = result.suggestions.prefix(2).joined(separator: " · ")
        presentPanel(
            actions: [.insert, .replaceSelection, .copy, .regenerate, .tabEdit, .cancel],
            title: suggestions.isEmpty ? "AI 结果" : "AI 结果 · \(suggestions)",
            result: result.text,
            enabled: true,
            purpose: .aiResult
        )
    }

    private func replaceText(_ original: String, with replacement: String, usesSelection: Bool) {
        if usesSelection {
            for _ in 0..<original.count { textDocumentProxy.deleteBackward() }
        }
        textDocumentProxy.insertText(replacement)
        if !usesSelection { composition.clear() }
    }

    // MARK: - Menus, privacy, clipboard

    private func showGlobeMenu() {
        presentPanel(
            actions: [.oneHanded, .settings, .ai, .privacy, .paste, .tone, .clearContext],
            title: "🌐 键盘菜单",
            result: nil,
            enabled: true,
            purpose: .globe
        )
    }

    private func handleGlobeAction(_ action: KeyboardPanelAction) {
        switch action {
        case .oneHanded:
            layoutState.advanceMode()
            buildKeys()
            applyLayoutState()
            showStatus("布局：\(layoutState.mode.title)")
        case .settings:
            if let url = URL(string: "inputmethod://settings") {
                extensionContext?.open(url, completionHandler: nil)
            }
        case .privacy:
            togglePrivacyMode()
        case .ai:
            openAIPanelFromSelection()
        case .paste:
            pasteFromClipboard()
        case .tone:
            showTonePanel()
        case .clearContext:
            clearSessionContext()
        default:
            break
        }
    }

    private func showTonePanel() {
        presentPanel(
            actions: [.toneConcise, .toneFormal, .toneRelaxed, .toneEmpathetic, .toneDetailed],
            title: "语气（支持详细）",
            result: nil,
            enabled: true,
            purpose: .tone
        )
    }

    private func applyTone(_ action: KeyboardPanelAction) {
        let tone: Tone
        switch action {
        case .toneConcise: tone = .concise
        case .toneFormal: tone = .formal
        case .toneRelaxed: tone = .relaxed
        case .toneEmpathetic: tone = .empathetic
        case .toneDetailed: tone = .detailed
        default: return
        }
        explicitTone = tone
        Task { [weak self] in _ = try? await self?.configManager.updateTone(tone) }
        showStatus("语气：\(tone.rawValue)")
    }

    private func togglePrivacyMode() {
        Task { [weak self] in
            guard let self else { return }
            let enabled = !self.configuration.privacy.privacyModeEnabled
            let updated = try? await self.configManager.updatePrivacy(privacyModeEnabled: enabled)
            DispatchQueue.main.async {
                if let updated {
                    self.configuration = updated
                    self.privacyGuard = PrivacyGuard(configuration: updated.privacy)
                }
                self.showStatus(enabled ? "隐私模式已开启" : "隐私模式已关闭")
            }
        }
    }

    private func clearSessionContext() {
        Task { [weak self] in
            guard let self else { return }
            await self.sessionContextStore.clear()
            _ = try? await self.configManager.clearSessionContext()
            DispatchQueue.main.async { self.showStatus("会话上下文已清除") }
        }
    }

    /// clipboardProtection 开启时只写不读，并显示明确的拦截状态。
    private func pasteFromClipboard() {
        guard !configuration.privacy.clipboardProtection else {
            showStatus("剪贴板保护已开启，已阻止读取")
            return
        }
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            showStatus("剪贴板为空")
            return
        }
        textDocumentProxy.insertText(text)
    }

    private var statisticsSensitive: Bool {
        configuration.privacy.privacyModeEnabled
            || FieldTypeDetector.detect(text: hostContextText(), appIdentifier: nil) != nil
    }

    private func hostContextText() -> String {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let after = textDocumentProxy.documentContextAfterInput ?? ""
        return before + composition.text + after
    }

    // MARK: - Trackpad / selection

    private func enterTrackpad() {
        isTrackpad = true
        isSelection = false
        playHaptic(.notification)
        trackpadView.isHidden = false
        trackpadLabel.text = "触控板模式 · 滑动移动光标"
        // 触控板/选态下始终提供悬浮 AI 工具栏，处理当前选中文本或缓冲内容。
        floatingAIToolbar.isHidden = false
        selectionHandles.forEach { $0.isHidden = true }
        updateLetterAlpha()
    }

    private func exitTrackpad() {
        isTrackpad = false
        isSelection = false
        trackpadView.isHidden = true
        floatingAIToolbar.isHidden = true
        selectionHandles.forEach { $0.isHidden = true }
        updateLetterAlpha()
        apply(gestureMachine.handle(.release))
    }

    private func enterSelection() {
        isSelection = true
        isTrackpad = true
        trackpadView.isHidden = false
        trackpadLabel.text = "选区模式 · 悬浮工具栏可处理选中文本"
        floatingAIToolbar.isHidden = false
        selectionHandles.forEach { $0.isHidden = false }
        updateLetterAlpha()
        playHaptic(.notification)
    }

    private func exitSelection() {
        isSelection = false
        floatingAIToolbar.isHidden = true
        selectionHandles.forEach { $0.isHidden = true }
    }

    private func updateLetterAlpha() {
        letterButtons.forEach { $0.alpha = isTrackpad ? 0.25 : 1 }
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
        enterSelection()
    }

    @objc private func twoFingerEntered() {
        let action = gestureMachine.handle(.secondFingerDown)
        apply(action)
        if !isSelection { enterSelection() }
    }

    @objc private func edgePanned(_ recognizer: UIScreenEdgePanGestureRecognizer) {
        switch recognizer.state {
        case .began:
            playHaptic(.selection)
            let zone: HotZone = recognizer.edges.contains(.left) ? .keyboardEdgeLeft : .keyboardEdgeRight
            let action = hotzoneEngine.action(for: zone, event: .tap(key: ""), gesture: &gestureMachine)
            apply(action)
        case .changed:
            let delta = recognizer.translation(in: view)
            apply(.cursorMove(dx: delta.x, dy: delta.y))
            recognizer.setTranslation(.zero, in: view)
        default:
            break
        }
    }

    @objc private func layoutPinched(_ pinch: UIPinchGestureRecognizer) {
        switch pinch.state {
        case .began, .changed:
            layoutState.scale = layoutState.clampedScale(layoutState.scale * pinch.scale)
            pinch.scale = 1
            applyLayoutState()
        default:
            break
        }
    }

    @objc private func layoutPanned(_ pan: UIPanGestureRecognizer) {
        guard pan.numberOfTouches == 2, layoutState.mode == .floating else { return }
        let delta = pan.translation(in: view)
        layoutState.floatingOffset.x += delta.x
        layoutState.floatingOffset.y += delta.y
        pan.setTranslation(.zero, in: view)
        applyLayoutState()
    }

    // MARK: - Public compatibility API

    /// 外部可用归一化坐标驱动热区（例如由自定义视图转发事件）。
    public func handleTouch(at point: CGPoint, event: GestureEvent, elapsed: TimeInterval = 0) -> GestureAction? {
        guard view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        let normalized = Point(
            x: Double(point.x / view.bounds.width),
            y: Double(point.y / view.bounds.height)
        )
        guard let hotZone = hotzoneEngine.zone(at: normalized) else { return nil }
        let action = hotzoneEngine.action(for: hotZone, event: event, elapsed: elapsed, gesture: &gestureMachine)
        apply(action)
        return action
    }

    public func commitComposition() {
        if let candidate = currentCandidates.first {
            insertCandidate(candidate)
            return
        }
        guard let expansion = composition.commit() else { return }
        insertExpansion(expansion)
    }

    public func handle(_ event: GestureEvent, elapsed: TimeInterval = 0) -> GestureAction {
        let action = gestureMachine.handle(event, elapsed: elapsed)
        apply(action)
        return action
    }

    // MARK: - Helpers

    private func showStatus(_ text: String) {
        currentCandidates = []
        allCandidates = []
        candidateButtons.forEach { $0.removeFromSuperview() }
        candidateButtons.removeAll()
        candidateScrollView.isHidden = true
        expandCandidatesButton.isHidden = true
        suggestionLabel.isHidden = false
        suggestionLabel.text = text
    }

    private func refreshKeyTitles() {
        for button in letterButtons {
            guard let key = button.accessibilityIdentifier else { continue }
            button.setTitle(displayTitle(for: key), for: .normal)
        }
    }

    private enum HapticKind { case selection, impact, notification }

    private func playHaptic(_ kind: HapticKind) {
        guard configuration.gesture.hapticsEnabled else { return }
        switch kind {
        case .selection: selectionFeedback.selectionChanged()
        case .impact: impactFeedback.impactOccurred()
        case .notification: UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func showKeyPopup(for button: UIButton) {
        guard configuration.gesture.keyPopupEnabled else { return }
        if keyPopupLabel == nil {
            let label = UILabel()
            label.font = .systemFont(ofSize: 18, weight: .semibold)
            label.textColor = .label
            label.backgroundColor = UIColor.systemBackground
            label.textAlignment = .center
            label.layer.cornerRadius = 8
            label.clipsToBounds = true
            label.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(label)
            keyPopupLabel = label
        }
        guard let label = keyPopupLabel else { return }
        label.text = button.title(for: .normal)
        label.removeConstraints(label.constraints)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: button.topAnchor, constant: -6),
            label.widthAnchor.constraint(equalToConstant: 44),
            label.heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    private func dismissKeyPopup() {
        keyPopupLabel?.removeFromSuperview()
        keyPopupLabel = nil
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

    private func showVariantPicker(for key: String, from button: UIButton) {
        dismissVariantPicker()
        let variants = variantText(for: key).split(separator: " ").map(String.init)
        guard !variants.isEmpty else { return }

        let picker = UIView()
        picker.backgroundColor = UIColor.systemBackground
        picker.layer.cornerRadius = 10
        picker.layer.shadowColor = UIColor.black.cgColor
        picker.layer.shadowOpacity = 0.2
        picker.layer.shadowRadius = 6
        picker.clipsToBounds = true
        picker.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(picker)

        let row = UIStackView()
        row.axis = .horizontal
        row.distribution = .fillEqually
        row.spacing = 2
        row.translatesAutoresizingMaskIntoConstraints = false
        picker.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: picker.topAnchor),
            row.leadingAnchor.constraint(equalTo: picker.leadingAnchor, constant: 4),
            row.trailingAnchor.constraint(equalTo: picker.trailingAnchor, constant: -4),
            row.bottomAnchor.constraint(equalTo: picker.bottomAnchor)
        ])

        for variant in variants {
            let label = UILabel()
            label.text = variant
            label.font = .systemFont(ofSize: 17)
            label.textAlignment = .center
            label.layer.cornerRadius = 6
            label.clipsToBounds = true
            row.addArrangedSubview(label)
            variantLabels.append(label)
        }

        NSLayoutConstraint.activate([
            picker.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            picker.bottomAnchor.constraint(equalTo: button.topAnchor, constant: -8),
            picker.widthAnchor.constraint(equalToConstant: min(320, view.bounds.width - 16)),
            picker.heightAnchor.constraint(equalToConstant: 44)
        ])
        variantPicker = picker
        variantKey = key
        variantSelectionIndex = nil
        updateVariantSelection(at: nil)
    }

    private func updateVariantSelection(at point: CGPoint?) {
        guard let picker = variantPicker, !variantLabels.isEmpty else { return }
        var index: Int?
        if let point {
            let local = picker.convert(point, from: keysContainer)
            let width = max(1, picker.bounds.width / CGFloat(variantLabels.count))
            index = max(0, min(variantLabels.count - 1, Int(local.x / width)))
        }
        variantSelectionIndex = index
        for (position, label) in variantLabels.enumerated() {
            label.backgroundColor = position == index
                ? UIColor.systemBlue.withAlphaComponent(0.25)
                : .clear
        }
    }

    private func commitVariantSelection() {
        guard let index = variantSelectionIndex,
              variantLabels.indices.contains(index),
              let variant = variantLabels[index].text else {
            dismissVariantPicker()
            return
        }
        dismissVariantPicker()
        composition.clear()
        textDocumentProxy.insertText(variant)
        updateSuggestions()
    }

    private func dismissVariantPicker() {
        variantPicker?.removeFromSuperview()
        variantPicker = nil
        variantLabels.removeAll()
        variantKey = nil
        variantSelectionIndex = nil
    }
}
