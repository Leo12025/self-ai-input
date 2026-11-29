import AVFoundation
import PhotosUI
import Speech
import UIKit
import UniformTypeIdentifiers
import Vision

private extension RecognitionSource {
    var title: String {
        switch self {
        case .speech: return "语音"
        case .clipboardImage: return "剪贴板图片"
        case .imageFile: return "图片文件"
        case .screenSelection: return "屏幕选取"
        case .photoLibrary: return "相册"
        case .camera: return "相机"
        }
    }
}

private enum MultimodalAIPanelAction: String, CaseIterable, Sendable {
    case polish
    case translate
    case summarize
    case reply
    case copy
    case edit
    case clear

    var title: String {
        switch self {
        case .polish: return "润色"
        case .translate: return "翻译"
        case .summarize: return "总结"
        case .reply: return "回复"
        case .copy: return "复制"
        case .edit: return "继续编辑"
        case .clear: return "清除"
        }
    }
}

/// 容器 App 内的 AI 操作卡片；样式与键盘扩展的 AIActionPanelView 保持一致，
/// 但动作集合按识别结果场景重新定义。
private final class MultimodalAIActionPanelView: UIView {
    var onAction: ((MultimodalAIPanelAction) -> Void)?

    private let titleLabel = UILabel()
    private let previewLabel = UILabel()
    private let buttonsStack = UIStackView()
    private var buttons: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        buildUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        buildUI()
    }

    private func buildUI() {
        backgroundColor = UIColor.systemBackground.withAlphaComponent(0.98)
        layer.cornerRadius = 14
        layer.borderWidth = 1
        layer.borderColor = UIColor.separator.cgColor
        clipsToBounds = true

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .secondaryLabel
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        previewLabel.font = .systemFont(ofSize: 14)
        previewLabel.textColor = .label
        previewLabel.numberOfLines = 3
        previewLabel.translatesAutoresizingMaskIntoConstraints = false

        buttonsStack.axis = .vertical
        buttonsStack.spacing = 6
        buttonsStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(titleLabel)
        addSubview(previewLabel)
        addSubview(buttonsStack)
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            previewLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            previewLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            previewLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            buttonsStack.topAnchor.constraint(equalTo: previewLabel.bottomAnchor, constant: 8),
            buttonsStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            buttonsStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            buttonsStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
    }

    func configure(source: RecognitionSource, text: String) {
        titleLabel.text = "AI 面板 · \(source.title)识别"
        previewLabel.text = text.count > 120 ? String(text.prefix(120)) + "…" : text
        rebuildButtons()
        isHidden = false
        alpha = 0
        UIView.animate(withDuration: 0.15) { self.alpha = 1 }
    }

    private func rebuildButtons() {
        buttons.forEach { $0.removeFromSuperview() }
        buttons.removeAll()
        buttonsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let actions = MultimodalAIPanelAction.allCases
        for start in stride(from: 0, to: actions.count, by: 3) {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = 6
            for index in start..<min(start + 3, actions.count) {
                let button = UIButton(type: .system)
                button.setTitle(actions[index].title, for: .normal)
                button.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
                button.heightAnchor.constraint(equalToConstant: 40).isActive = true
                button.layer.cornerRadius = 8
                button.backgroundColor = UIColor.secondarySystemBackground
                button.tag = index
                button.addTarget(self, action: #selector(actionTapped(_:)), for: .touchUpInside)
                row.addArrangedSubview(button)
                buttons.append(button)
            }
            buttonsStack.addArrangedSubview(row)
        }
    }

    @objc private func actionTapped(_ button: UIButton) {
        let actions = MultimodalAIPanelAction.allCases
        guard actions.indices.contains(button.tag) else { return }
        onAction?(actions[button.tag])
    }
}

/// 容器 App 的语音/OCR 入口：结果先进入 AI 面板，不在宿主 App 中自动上屏。
final class MultimodalViewController: UIViewController,
    SFSpeechRecognizerDelegate,
    UIDocumentPickerDelegate,
    PHPickerViewControllerDelegate,
    UIImagePickerControllerDelegate,
    UINavigationControllerDelegate
{
    private let manager: ConfigManager
    private let sessionContextStore: SessionContextStore
    private let secretStore = KeychainSecretStore(accessGroup: AppGroup.keychainAccessGroup)
    private var configuration: InputConfiguration
    private var aiService: any AICommandServicing = MockAIService()

    var onConfigurationChanged: ((InputConfiguration) -> Void)?

    private let toneOptions: [Tone] = [.concise, .formal, .relaxed, .empathetic, .detailed]
    private var selectedTone: Tone
    private var currentResult: RecognitionResult?
    private var lastAIOutput: String?

    // MARK: - Speech state

    private var audioEngine: AVAudioEngine?
    private var speechRequest: SFSpeechAudioBufferRecognitionRequest?
    private var speechTask: SFSpeechRecognitionTask?
    private var speechRecognizer: SFSpeechRecognizer?
    private var speechLocaleIdentifier: String?
    private var speechTapInstalled = false
    private var speechFinalHandled = false
    private var partialTranscript = ""
    private var isSpeechRunning: Bool { audioEngine != nil || speechRequest != nil }

    // MARK: - UI

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let statusLabel = UILabel()
    private let speechButton = UIButton(type: .system)
    private let clipboardButton = UIButton(type: .system)
    private let fileButton = UIButton(type: .system)
    private let photoButton = UIButton(type: .system)
    private let cameraButton = UIButton(type: .system)
    private let resultTextView = UITextView()
    private let resultMetaLabel = UILabel()
    private let aiOutputLabel = UILabel()
    private let aiPanel = MultimodalAIActionPanelView()
    private let enabledSwitch = UISwitch()
    private let localeTextField = UITextField()
    private let onDeviceSwitch = UISwitch()
    private let showPanelSwitch = UISwitch()
    private let toneSegmented = UISegmentedControl(items: ["简洁", "正式", "轻松", "共情", "详细"])

    init(
        manager: ConfigManager,
        configuration: InputConfiguration,
        sessionContextStore: SessionContextStore = SessionContextStore()
    ) {
        self.manager = manager
        self.configuration = configuration
        self.sessionContextStore = sessionContextStore
        self.selectedTone = configuration.ai.tone
        super.init(nibName: nil, bundle: nil)
        title = "语音与 OCR"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        cleanupSpeech(updateUI: false)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        apply(configuration: configuration)
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadConfiguration()
    }

    // MARK: - UI construction

    private func buildUI() {
        view.backgroundColor = .systemGroupedBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -32)
        ])

        let intro = UILabel()
        intro.text = "识别结果默认先进入 AI 面板，不会自动插入到其他 App。"
        intro.font = .systemFont(ofSize: 13)
        intro.textColor = .secondaryLabel
        intro.numberOfLines = 0

        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textColor = .secondaryLabel
        statusLabel.numberOfLines = 0

        styleButton(speechButton, title: "语音输入")
        styleButton(clipboardButton, title: "剪贴板图片")
        styleButton(fileButton, title: "图片文件")
        styleButton(photoButton, title: "相册")
        styleButton(cameraButton, title: "相机")
        speechButton.addTarget(self, action: #selector(speechButtonTapped), for: .touchUpInside)
        clipboardButton.addTarget(self, action: #selector(clipboardButtonTapped), for: .touchUpInside)
        fileButton.addTarget(self, action: #selector(fileButtonTapped), for: .touchUpInside)
        photoButton.addTarget(self, action: #selector(photoButtonTapped), for: .touchUpInside)
        cameraButton.addTarget(self, action: #selector(cameraButtonTapped), for: .touchUpInside)

        let firstRow = UIStackView(arrangedSubviews: [speechButton, clipboardButton])
        let secondRow = UIStackView(arrangedSubviews: [fileButton, photoButton])
        let thirdRow = UIStackView(arrangedSubviews: [cameraButton])
        [firstRow, secondRow, thirdRow].forEach {
            $0.axis = .horizontal
            $0.distribution = .fillEqually
            $0.spacing = 8
        }
        let buttonGrid = UIStackView(arrangedSubviews: [firstRow, secondRow, thirdRow])
        buttonGrid.axis = .vertical
        buttonGrid.spacing = 8

        let resultTitle = UILabel()
        resultTitle.text = "识别结果（可编辑）"
        resultTitle.font = .systemFont(ofSize: 15, weight: .semibold)

        resultTextView.font = .systemFont(ofSize: 14)
        resultTextView.layer.cornerRadius = 8
        resultTextView.layer.borderColor = UIColor.separator.cgColor
        resultTextView.layer.borderWidth = 1
        resultTextView.heightAnchor.constraint(equalToConstant: 120).isActive = true

        resultMetaLabel.font = .systemFont(ofSize: 12)
        resultMetaLabel.textColor = .secondaryLabel
        resultMetaLabel.numberOfLines = 0

        let aiTitle = UILabel()
        aiTitle.text = "AI 输出"
        aiTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        aiOutputLabel.font = .systemFont(ofSize: 14)
        aiOutputLabel.numberOfLines = 0
        aiOutputLabel.textColor = .label

        aiPanel.onAction = { [weak self] action in
            self?.handleAIAction(action)
        }
        aiPanel.isHidden = true

        let settingsTitle = UILabel()
        settingsTitle.text = "识别设置"
        settingsTitle.font = .systemFont(ofSize: 15, weight: .semibold)

        enabledSwitch.addTarget(self, action: #selector(settingChanged), for: .valueChanged)
        onDeviceSwitch.addTarget(self, action: #selector(settingChanged), for: .valueChanged)
        showPanelSwitch.addTarget(self, action: #selector(settingChanged), for: .valueChanged)
        localeTextField.borderStyle = .roundedRect
        localeTextField.font = .systemFont(ofSize: 14)
        localeTextField.placeholder = "例如 zh-CN，留空跟随系统"
        localeTextField.addTarget(self, action: #selector(settingChanged), for: .editingDidEnd)
        toneSegmented.addTarget(self, action: #selector(toneChanged), for: .valueChanged)

        contentStack.addArrangedSubview(intro)
        contentStack.addArrangedSubview(statusLabel)
        contentStack.addArrangedSubview(buttonGrid)
        contentStack.addArrangedSubview(resultTitle)
        contentStack.addArrangedSubview(resultTextView)
        contentStack.addArrangedSubview(resultMetaLabel)
        contentStack.addArrangedSubview(aiTitle)
        contentStack.addArrangedSubview(aiOutputLabel)
        contentStack.addArrangedSubview(aiPanel)
        contentStack.addArrangedSubview(settingsTitle)
        contentStack.addArrangedSubview(switchRow(
            title: "启用多模态输入",
            detail: "关闭后所有识别入口都会给出提示。",
            control: enabledSwitch
        ))
        contentStack.addArrangedSubview(localeRow())
        contentStack.addArrangedSubview(switchRow(
            title: "优先使用设备端识别",
            detail: "设备不支持离线识别时会明确提示并回退在线识别。",
            control: onDeviceSwitch
        ))
        contentStack.addArrangedSubview(switchRow(
            title: "识别后先显示 AI 面板",
            detail: "关闭后识别文本会直接复制，iOS 键盘无法注入宿主 App。",
            control: showPanelSwitch
        ))
        contentStack.addArrangedSubview(toneRow())
    }

    private func styleButton(_ button: UIButton, title: String) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        button.backgroundColor = UIColor.secondarySystemGroupedBackground
        button.layer.cornerRadius = 10
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
    }

    private func switchRow(title: String, detail: String, control: UISwitch) -> UIView {
        let labels = UIStackView()
        labels.axis = .vertical
        labels.spacing = 2

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 14)
        let detailLabel = UILabel()
        detailLabel.text = detail
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0
        labels.addArrangedSubview(titleLabel)
        labels.addArrangedSubview(detailLabel)

        let row = UIStackView(arrangedSubviews: [labels, control])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        control.setContentHuggingPriority(.required, for: .horizontal)
        return row
    }

    private func localeRow() -> UIView {
        let label = UILabel()
        label.text = "识别语言（留空跟随系统）"
        label.font = .systemFont(ofSize: 14)
        let row = UIStackView(arrangedSubviews: [label, localeTextField])
        row.axis = .vertical
        row.spacing = 6
        return row
    }

    private func toneRow() -> UIView {
        let label = UILabel()
        label.text = "语气（含详细）"
        label.font = .systemFont(ofSize: 14)
        let row = UIStackView(arrangedSubviews: [label, toneSegmented])
        row.axis = .vertical
        row.spacing = 6
        return row
    }

    // MARK: - Configuration

    private func reloadConfiguration() {
        Task { [weak self] in
            guard let self else { return }
            let loaded = (try? await self.manager.load(forceRefresh: true)) ?? self.configuration
            let service = AIServiceFactory.makeService(configuration: loaded.ai, secrets: self.secretStore)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.apply(configuration: loaded, service: service)
            }
        }
    }

    private func apply(configuration: InputConfiguration, service: (any AICommandServicing)? = nil) {
        self.configuration = configuration
        if let service { aiService = service }
        enabledSwitch.isOn = configuration.multimodal.enabled
        localeTextField.text = configuration.multimodal.localeIdentifier ?? ""
        onDeviceSwitch.isOn = configuration.multimodal.preferOnDeviceRecognition
        showPanelSwitch.isOn = configuration.multimodal.showAIpanelAfterRecognition
        if let index = toneOptions.firstIndex(of: configuration.ai.tone) {
            selectedTone = configuration.ai.tone
            toneSegmented.selectedSegmentIndex = index
        }
        let configured = AIServiceFactory.isConfigured(configuration: configuration.ai, secrets: secretStore)
        setStatus(configured
            ? "AI 服务已配置；识别结果将先进入 AI 面板。"
            : "未配置云端 AI 密钥，将使用本地后备；识别结果仍先进入 AI 面板。")
    }

    @objc private func settingChanged() {
        persistMultimodalSettings()
    }

    @objc private func toneChanged() {
        guard toneSegmented.selectedSegmentIndex >= 0,
              toneSegmented.selectedSegmentIndex < toneOptions.count else { return }
        let tone = toneOptions[toneSegmented.selectedSegmentIndex]
        selectedTone = tone
        Task { [weak self] in
            guard let self else { return }
            do {
                let updated = try await self.manager.updateTone(tone)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.configuration = updated
                    self.onConfigurationChanged?(updated)
                    self.setStatus("语气已设为 \(Self.toneTitle(tone))")
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.setStatus("语气保存失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func persistMultimodalSettings() {
        let enabled = enabledSwitch.isOn
        let rawLocale = localeTextField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let localeUpdate: String?? = .some(rawLocale.isEmpty ? nil : rawLocale)
        let preferOnDevice = onDeviceSwitch.isOn
        let showPanel = showPanelSwitch.isOn
        Task { [weak self] in
            guard let self else { return }
            do {
                let updated = try await self.manager.updateMultimodal(
                    enabled: enabled,
                    localeIdentifier: localeUpdate,
                    preferOnDeviceRecognition: preferOnDevice,
                    showAIpanelAfterRecognition: showPanel
                )
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.configuration = updated
                    self.onConfigurationChanged?(updated)
                    self.setStatus("识别设置已保存")
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.setStatus("识别设置保存失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func resolvedLocaleIdentifier() -> String {
        let configured = configuration.multimodal.localeIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return configured.isEmpty ? Locale.current.identifier : configured
    }

    private static func toneTitle(_ tone: Tone) -> String {
        switch tone {
        case .concise: return "简洁"
        case .formal: return "正式"
        case .relaxed: return "轻松"
        case .empathetic: return "共情"
        case .detailed: return "详细"
        }
    }

    // MARK: - Actions

    @objc private func speechButtonTapped() {
        if isSpeechRunning {
            stopSpeechRecognition()
        } else {
            startSpeechRecognition()
        }
    }

    @objc private func clipboardButtonTapped() {
        guard configuration.multimodal.enabled else {
            setStatus("多模态输入已关闭，请先在识别设置中开启。")
            return
        }
        if configuration.privacy.clipboardProtection {
            setStatus("剪贴板保护已开启：仅在本次确认后读取剪贴板图片。")
            let alert = UIAlertController(
                title: "剪贴板保护",
                message: "应用不会自动读取剪贴板。是否允许本次读取其中的图片？",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "本次允许读取", style: .default) { [weak self] _ in
                self?.readClipboardImage()
            })
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            present(alert, animated: true)
        } else {
            readClipboardImage()
        }
    }

    private func readClipboardImage() {
        guard let image = UIPasteboard.general.image else {
            setStatus("剪贴板中没有图片。")
            return
        }
        recognize(image: image, source: .clipboardImage)
    }

    @objc private func fileButtonTapped() {
        guard configuration.multimodal.enabled else {
            setStatus("多模态输入已关闭，请先在识别设置中开启。")
            return
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.image], asCopy: true)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func photoButtonTapped() {
        guard configuration.multimodal.enabled else {
            setStatus("多模态输入已关闭，请先在识别设置中开启。")
            return
        }
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func cameraButtonTapped() {
        guard configuration.multimodal.enabled else {
            setStatus("多模态输入已关闭，请先在识别设置中开启。")
            return
        }
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            setStatus("此设备不支持相机拍照。")
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier]
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    // MARK: - Speech recognition

    private func startSpeechRecognition() {
        guard !isSpeechRunning else { return }
        guard configuration.multimodal.enabled else {
            setStatus("多模态输入已关闭，请先在识别设置中开启。")
            return
        }
        setStatus("正在请求语音与麦克风权限…")
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard status == .authorized else {
                    self.setStatus(Self.speechAuthorizationMessage(status))
                    return
                }
                AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        guard granted else {
                            self.setStatus("麦克风权限未授予：请在系统设置中允许“灵犀”使用麦克风。")
                            return
                        }
                        self.beginSpeechSession()
                    }
                }
            }
        }
    }

    private static func speechAuthorizationMessage(_ status: SFSpeechRecognizerAuthorizationStatus) -> String {
        switch status {
        case .denied:
            return "语音识别权限被拒绝：请在系统设置中允许“灵犀”使用语音识别。"
        case .restricted:
            return "语音识别受设备限制，无法使用。"
        case .notDetermined:
            return "语音识别权限尚未确定，请再次点击重试。"
        case .authorized:
            return "语音识别已授权。"
        @unknown default:
            return "语音识别权限状态未知，无法启动。"
        }
    }

    private func beginSpeechSession() {
        let identifier = resolvedLocaleIdentifier()
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier)) else {
            setStatus("不支持的语音识别语言：\(identifier)")
            return
        }
        guard recognizer.isAvailable else {
            setStatus("语音识别服务暂不可用，请稍后重试。")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        let preferOnDevice = configuration.multimodal.preferOnDeviceRecognition
        let canUseOnDevice = recognizer.supportsOnDeviceRecognition
        request.requiresOnDeviceRecognition = preferOnDevice && canUseOnDevice
        let onDeviceFallbackNotice = preferOnDevice && !canUseOnDevice
            ? "设备不支持离线识别，本次将使用在线识别（音频可能上传）。"
            : ""

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            setStatus("音频会话启动失败：\(error.localizedDescription)")
            return
        }

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            setStatus("麦克风启动失败：\(error.localizedDescription)")
            return
        }

        speechRecognizer = recognizer
        speechRequest = request
        audioEngine = engine
        speechTapInstalled = true
        speechLocaleIdentifier = identifier
        speechFinalHandled = false
        partialTranscript = ""
        currentResult = nil
        lastAIOutput = nil
        resultTextView.text = ""
        resultMetaLabel.text = ""
        aiOutputLabel.text = "尚未执行 AI 操作"
        aiPanel.isHidden = true
        updateSpeechButton()
        setStatus(onDeviceFallbackNotice + "正在聆听… 再次点击“停止语音识别”结束。")

        let task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    self.partialTranscript = text
                    if result.isFinal {
                        guard !self.speechFinalHandled else { return }
                        self.speechFinalHandled = true
                        let confidence = Self.averageConfidence(of: result.bestTranscription.segments)
                        self.cleanupSpeech()
                        self.commitSpeech(
                            text: text,
                            localeIdentifier: identifier,
                            confidence: confidence
                        )
                    } else {
                        self.resultTextView.text = text
                        self.setStatus("正在识别… 已转写 \(text.count) 字。")
                    }
                }
                if let error {
                    guard !self.speechFinalHandled else { return }
                    self.speechFinalHandled = true
                    let partial = self.partialTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.cleanupSpeech()
                    if partial.isEmpty {
                        self.setStatus("语音识别失败：\(error.localizedDescription)")
                    } else {
                        self.commitSpeech(text: partial, localeIdentifier: identifier, confidence: nil)
                    }
                }
            }
        }
        speechTask = task
    }

    private func stopSpeechRecognition() {
        guard isSpeechRunning else { return }
        setStatus("正在结束语音识别…")
        let text = partialTranscript
        let identifier = speechLocaleIdentifier ?? resolvedLocaleIdentifier()
        speechRequest?.endAudio()
        speechTask?.finish()
        speechFinalHandled = true
        cleanupSpeech()
        commitSpeech(text: text, localeIdentifier: identifier, confidence: nil)
    }

    private func cleanupSpeech(updateUI: Bool = true) {
        if speechTapInstalled, let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            speechTapInstalled = false
        }
        if let engine = audioEngine, engine.isRunning {
            engine.stop()
        }
        audioEngine = nil
        speechTask?.cancel()
        speechTask = nil
        speechRequest = nil
        speechRecognizer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if updateUI { updateSpeechButton() }
    }

    private func updateSpeechButton() {
        speechButton.setTitle(isSpeechRunning ? "停止语音识别" : "语音输入", for: .normal)
    }

    private static func averageConfidence(of segments: [SFTranscriptionSegment]) -> Double? {
        guard !segments.isEmpty else { return nil }
        let total = segments.reduce(Double(0)) { $0 + Double($1.confidence) }
        return total / Double(segments.count)
    }

    func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool) {
        DispatchQueue.main.async { [weak self] in
            self?.setStatus(available ? "语音识别服务可用。" : "语音识别服务暂不可用。")
        }
    }

    private func commitSpeech(text: String, localeIdentifier: String, confidence: Double?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            setStatus("未识别到语音内容。")
            return
        }
        let result = RecognitionResult(
            text: trimmed,
            source: .speech,
            localeIdentifier: localeIdentifier,
            confidence: confidence,
            createdAt: Date()
        )
        accept(result: result)
    }

    // MARK: - OCR

    private func recognize(image: UIImage, source: RecognitionSource) {
        guard configuration.multimodal.enabled else {
            setStatus("多模态输入已关闭，请先在识别设置中开启。")
            return
        }
        guard let cgImage = image.cgImage else {
            setStatus("图片格式无法识别。")
            return
        }
        setStatus("正在识别图片文字…")
        let identifier = resolvedLocaleIdentifier()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            if let languages = Self.visionLanguages(for: identifier) {
                request.recognitionLanguages = languages
            }
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.setStatus("OCR 识别失败：\(error.localizedDescription)")
                }
                return
            }
            let observations = request.results ?? []
            let candidates = observations.compactMap { $0.topCandidates(1).first }
            let text = candidates.map(\.string).joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let confidences = candidates.map { Double($0.confidence) }
            let confidence = confidences.isEmpty
                ? nil
                : confidences.reduce(Double(0), +) / Double(confidences.count)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard !text.isEmpty else {
                    self.setStatus("未在图片中识别到文字。")
                    return
                }
                let result = RecognitionResult(
                    text: text,
                    source: source,
                    localeIdentifier: identifier,
                    confidence: confidence,
                    createdAt: Date()
                )
                self.accept(result: result)
            }
        }
    }

    private static func visionLanguages(for identifier: String) -> [String]? {
        let request = VNRecognizeTextRequest()
        guard let supported = try? request.supportedRecognitionLanguages() else { return nil }
        if supported.contains(identifier) { return [identifier] }
        guard let code = identifier.split(separator: "-").first.map(String.init) else { return nil }
        let matches = supported.filter { $0 == code || $0.hasPrefix(code + "-") }
        return matches.isEmpty ? nil : matches
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        guard let image = UIImage(contentsOfFile: url.path) else {
            setStatus("无法读取所选图片文件。")
            return
        }
        recognize(image: image, source: .imageFile)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        setStatus("已取消选择图片文件。")
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }
        guard provider.canLoadObject(ofClass: UIImage.self) else {
            setStatus("所选项目不是图片。")
            return
        }
        provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard let image = object as? UIImage else {
                    self.setStatus("无法读取所选照片。")
                    return
                }
                self.recognize(image: image, source: .photoLibrary)
            }
        }
    }

    func imagePickerController(
        _ picker: UIImagePickerController,
        didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
        picker.dismiss(animated: true)
        guard let image = info[.originalImage] as? UIImage else {
            setStatus("无法读取拍摄的照片。")
            return
        }
        recognize(image: image, source: .camera)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
        setStatus("已取消拍照。")
    }

    // MARK: - Result and AI panel

    private func accept(result: RecognitionResult) {
        currentResult = result
        Task { await EfficiencyStatsStore.shared.recordRecognition(source: result.source) }
        lastAIOutput = nil
        resultTextView.text = result.text
        resultMetaLabel.text = Self.metadata(for: result)
        aiOutputLabel.text = "尚未执行 AI 操作"

        if configuration.multimodal.showAIpanelAfterRecognition {
            aiPanel.configure(source: result.source, text: result.text)
            setStatus("识别完成（\(result.source.title)），结果已进入 AI 面板；不会自动上屏。")
        } else {
            aiPanel.isHidden = true
            UIPasteboard.general.string = result.text
            let message = "识别文本已复制。iOS 键盘扩展无法把容器 App 的文本直接注入宿主 App，请在目标 App 中粘贴。"
            setStatus(message)
            showNotice(title: "已复制识别文本", message: message)
        }
    }

    private static func metadata(for result: RecognitionResult) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        let confidence = result.confidence.map { String(format: "%.0f%%", $0 * 100) } ?? "未提供"
        return "来源：\(result.source.title) · 语言：\(result.localeIdentifier) · 置信度：\(confidence) · \(formatter.string(from: result.createdAt))"
    }

    private func handleAIAction(_ action: MultimodalAIPanelAction) {
        switch action {
        case .copy:
            let text = lastAIOutput ?? resultTextView.text ?? ""
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                setStatus("没有可复制的内容。")
                return
            }
            UIPasteboard.general.string = text
            setStatus(lastAIOutput == nil ? "已复制识别文本。" : "已复制 AI 结果。")
        case .edit:
            resultTextView.becomeFirstResponder()
            resultTextView.selectedRange = NSRange(location: 0, length: (resultTextView.text as NSString).length)
            setStatus("继续编辑：可直接修改识别文本，AI 操作会使用最新文本。")
        case .clear:
            currentResult = nil
            lastAIOutput = nil
            resultTextView.text = ""
            resultMetaLabel.text = ""
            aiOutputLabel.text = "尚未执行 AI 操作"
            aiPanel.isHidden = true
            setStatus("已清除识别结果与 AI 输出。")
        case .polish, .translate, .summarize, .reply:
            runAI(action: action)
        }
    }

    private func runAI(action: MultimodalAIPanelAction) {
        guard currentResult != nil else {
            setStatus("请先完成一次识别。")
            return
        }
        let text = resultTextView.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            setStatus("识别文本为空，无法执行 AI 操作。")
            return
        }

        let snapshot = configuration
        let guardService = PrivacyGuard(configuration: snapshot.privacy)
        let decision = guardService.canUseCloud(
            text: text,
            fieldType: snapshot.privacy.privacyModeEnabled ? "password" : nil,
            detectedFieldType: FieldTypeDetector.detect(text: text, appIdentifier: nil)
        )
        guard decision.allowed else {
            setStatus("隐私拦截：\(decision.blockedCategory?.rawValue ?? "敏感内容")，未发送给 AI。")
            return
        }

        let outgoingText = snapshot.privacy.redactBeforeSend ? Redactor.redact(text) : text
        let tone = selectedTone
        let command: AICommand
        switch action {
        case .polish: command = .polish(outgoingText, tone: tone)
        case .translate: command = .translate(outgoingText)
        case .summarize: command = .summarize(outgoingText)
        case .reply: command = .reply(outgoingText, tone: tone)
        default: return
        }
        var context = AIContext(text: outgoingText, selection: nil, appIdentifier: nil, tone: tone)
        let service = aiService
        setStatus("AI 处理中（语气：\(Self.toneTitle(tone))）…")

        Task { [weak self] in
            guard let self else { return }
            if snapshot.privacy.sessionContextEnabled {
                context.text = await self.sessionContextStore.apply(to: context.text)
            }
            do {
                let result: AIResult
                do {
                    result = try await service.run(command, context: context)
                } catch {
                    guard snapshot.ai.localFallbackEnabled else { throw error }
                    let fallback = AIServiceFactory.makeFallbackService(configuration: snapshot.ai)
                    result = try await fallback.run(command, context: context)
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    let suggestions = result.suggestions.prefix(3).joined(separator: " · ")
                    self.lastAIOutput = result.text
                    self.aiOutputLabel.text = suggestions.isEmpty
                        ? "\(action.title)：\(result.text)"
                        : "\(action.title)：\(result.text)\n建议：\(suggestions)"
                    self.setStatus("AI 处理完成（语气：\(Self.toneTitle(tone))）。")
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.setStatus("AI 请求失败，已保留识别文本：\(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - Helpers

    private func setStatus(_ message: String) {
        if Thread.isMainThread {
            statusLabel.text = message
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.statusLabel.text = message
            }
        }
    }

    private func showNotice(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        if Thread.isMainThread {
            guard presentedViewController == nil else { return }
            present(alert, animated: true)
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.presentedViewController == nil else { return }
                self.present(alert, animated: true)
            }
        }
    }
}
