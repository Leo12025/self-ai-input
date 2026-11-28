import UIKit

/// 分享扩展：接收分享文本 → 调用 AI → 展示结果。
public final class ShareViewController: UIViewController {
    private let resultLabel = UILabel()
    private let statusLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let configManager: ConfigManager
    private let secretStore = KeychainSecretStore(accessGroup: AppGroup.keychainAccessGroup)
    private var aiService: any AICommandServicing = MockAIService()

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        let fallback = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = AppGroup.containerURL() ?? fallback
        self.configManager = ConfigManager(store: FileConfigStore(directory: directory))
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        Task { [weak self] in
            guard let self,
                  let configuration = try? await self.configManager.load(forceRefresh: true) else { return }
            self.aiService = AIServiceFactory.makeService(
                configuration: configuration.ai,
                secrets: self.secretStore
            )
        }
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
            Task { [weak self] in
                guard let self else { return }
                let result = await self.handleSharedText(text)
                DispatchQueue.main.async {
                    self.resultLabel.text = result
                    self.statusLabel.text = "处理完成"
                }
            }
        }
    }

    public func handleSharedText(_ text: String) async -> String {
        guard let command = AICommandParser.parse("/润色 \(text)") else {
            return "无法生成 AI 命令"
        }
        do {
            let result = try await aiService.run(command, context: AIContext(text: text))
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

    private func setupUI() {
        view.backgroundColor = .systemBackground

        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textColor = .secondaryLabel
        statusLabel.text = "正在处理…"

        resultLabel.font = .systemFont(ofSize: 15)
        resultLabel.numberOfLines = 0
        resultLabel.text = ""

        closeButton.setTitle("完成", for: .normal)
        closeButton.titleLabel?.font = .boldSystemFont(ofSize: 16)
        closeButton.addTarget(self, action: #selector(done), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [statusLabel, resultLabel, closeButton])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20)
        ])
    }

    @objc private func done() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
