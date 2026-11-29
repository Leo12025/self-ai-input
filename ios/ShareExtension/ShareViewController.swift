import UIKit

/// 分享扩展：接收分享文本 → 选择命令 → 调用 AI → 展示结果。
public final class ShareViewController: UIViewController {
    private enum ShareCommand: String, CaseIterable, Equatable {
        case polish = "润色"
        case translate = "翻译"
        case summarize = "总结"
        case reply = "回复"

        /// 复用 InputCore 的命令解析器，避免另起一套命令语义。
        func makeAICommand(for text: String) -> AICommand? {
            AICommandParser.parse("/\(rawValue) \(text)")
        }
    }

    private let resultLabel = UILabel()
    private let statusLabel = UILabel()
    private let commandControl = UISegmentedControl(items: ShareCommand.allCases.map(\.rawValue))
    private let closeButton = UIButton(type: .system)
    private let secretStore: KeychainSecretStore
    /// 初始化时同步构造，杜绝首次操作误用 Mock 的竞态；收到 Darwin 通知后按新配置重建。
    private var aiService: any AICommandServicing
    private var usesCloudAI: Bool
    /// Darwin 跨进程配置通知观察者；viewDidLoad 注册一次，deinit 取消。
    private var configObserver: ConfigCrossProcessObserver?
    private var sharedText: String?

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        let fallback = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = AppGroup.containerURL() ?? fallback
        let configuration = Self.loadConfiguration(from: directory)
        let secretStore = KeychainSecretStore(accessGroup: AppGroup.keychainAccessGroup)

        let resolved = Self.resolveService(configuration: configuration, secretStore: secretStore)
        self.secretStore = secretStore
        self.aiService = resolved.service
        self.usesCloudAI = resolved.usesCloudAI
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        // 容器 App 更新配置后重建 AI 服务，避免本次分享继续使用旧配置/旧密钥。
        if configObserver == nil {
            configObserver = ConfigDidChangeNotification.observeCrossProcess(on: .main) { [weak self] in
                self?.reloadConfiguration()
            }
        }
    }

    deinit {
        configObserver?.cancel()
        configObserver = nil
    }

    public override func beginRequest(with context: NSExtensionContext) {
        loadSharedText(from: context) { [weak self] text in
            guard let self else { return }
            guard let text, !text.isEmpty else {
                DispatchQueue.main.async {
                    self.statusLabel.text = "没有收到可处理的文本"
                }
                return
            }
            DispatchQueue.main.async {
                self.sharedText = text
                self.processSharedText()
            }
        }
    }

    /// 保留旧入口时默认沿用之前的“润色”语义。
    public func handleSharedText(_ text: String) async -> String {
        await handleSharedText(text, command: .polish)
    }

    private func handleSharedText(_ text: String, command: ShareCommand) async -> String {
        guard let aiCommand = command.makeAICommand(for: text) else {
            return "无法生成 AI 命令"
        }
        do {
            let result = try await aiService.run(aiCommand, context: AIContext(text: text))
            return result.text
        } catch {
            return "AI 请求失败：\(error.localizedDescription)\n原文：\(text)"
        }
    }

    private func loadSharedText(from context: NSExtensionContext, completion: @escaping (String?) -> Void) {
        let items = context.inputItems as? [NSExtensionItem] ?? []
        let attachments = items.flatMap { $0.attachments ?? [] }
            .filter { $0.hasItemConformingToTypeIdentifier("public.plain-text") }
        guard !attachments.isEmpty else {
            completion(nil)
            return
        }
        let lock = NSLock()
        var finished = false
        let finish: (String?) -> Void = { text in
            lock.lock()
            guard !finished else { lock.unlock(); return }
            finished = true
            lock.unlock()
            completion(text)
        }
        for attachment in attachments {
            attachment.loadItem(forTypeIdentifier: "public.plain-text", options: nil) { object, _ in
                finish(object as? String)
            }
        }
    }

    private static func loadConfiguration(from directory: URL) -> InputConfiguration {
        let fileURL = directory.appendingPathComponent(AppGroup.configurationFileName)
        guard let data = try? Data(contentsOf: fileURL),
              let configuration = try? JSONDecoder().decode(InputConfiguration.self, from: data)
        else { return .default }
        return configuration
    }

    private static func resolveService(
        configuration: InputConfiguration,
        secretStore: KeychainSecretStore
    ) -> (service: any AICommandServicing, usesCloudAI: Bool) {
        let configured = AIServiceFactory.isConfigured(configuration: configuration.ai, secrets: secretStore)
        let service = configured
            ? AIServiceFactory.makeService(configuration: configuration.ai, secrets: secretStore)
            : LocalAIService()
        // makeService 在端点无效时仍可能退回 Mock；这里统一转为显式本地后备。
        let cloudReady = !(service is MockAIService)
        return (cloudReady ? service : LocalAIService(), cloudReady)
    }

    /// Darwin 通知到达后用 App Group 中的最新配置重建 AI 服务与状态提示。
    private func reloadConfiguration() {
        let fallback = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = AppGroup.containerURL() ?? fallback
        let resolved = Self.resolveService(
            configuration: Self.loadConfiguration(from: directory),
            secretStore: secretStore
        )
        aiService = resolved.service
        usesCloudAI = resolved.usesCloudAI
        if sharedText == nil {
            statusLabel.text = idleStatusText
        }
    }

    private var selectedCommand: ShareCommand {
        let index = commandControl.selectedSegmentIndex
        return ShareCommand.allCases.indices.contains(index) ? ShareCommand.allCases[index] : .polish
    }

    private var idleStatusText: String {
        usesCloudAI ? "等待分享文本…" : "本地后备（未配置云端密钥）"
    }

    private var doneStatusText: String {
        usesCloudAI ? "处理完成" : "处理完成 · 本地后备"
    }

    private func processSharedText() {
        guard let text = sharedText, !text.isEmpty else { return }
        let command = selectedCommand
        statusLabel.text = usesCloudAI ? "正在处理…" : "正在处理…（本地后备）"
        resultLabel.text = ""
        Task { [weak self] in
            guard let self else { return }
            let result = await self.handleSharedText(text, command: command)
            DispatchQueue.main.async {
                // 用户切换命令后忽略旧结果，避免展示过期内容。
                guard self.sharedText == text, self.selectedCommand == command else { return }
                self.resultLabel.text = result
                self.statusLabel.text = self.doneStatusText
            }
        }
    }

    private func setupUI() {
        view.backgroundColor = .systemBackground

        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textColor = .secondaryLabel
        statusLabel.text = idleStatusText

        resultLabel.font = .systemFont(ofSize: 15)
        resultLabel.numberOfLines = 0
        resultLabel.text = ""

        commandControl.selectedSegmentIndex = 0
        commandControl.addTarget(self, action: #selector(commandChanged), for: .valueChanged)

        closeButton.setTitle("完成", for: .normal)
        closeButton.titleLabel?.font = .boldSystemFont(ofSize: 16)
        closeButton.addTarget(self, action: #selector(done), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [commandControl, statusLabel, resultLabel, closeButton])
        stack.axis = .vertical
        stack.spacing = 12

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        view.addSubview(scrollView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
    }

    @objc private func commandChanged() {
        processSharedText()
    }

    @objc private func done() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
