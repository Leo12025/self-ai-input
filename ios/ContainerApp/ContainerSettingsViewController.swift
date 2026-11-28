import UIKit

public final class ContainerSettingsViewController: UIViewController {
    private let endpointField = UITextField()
    private let modelField = UITextField()
    private let apiKeyField = UITextField()
    private let clearKeySwitch = UISwitch()
    private let privacySwitch = UISwitch()
    private let cloudSwitch = UISwitch()
    private let statusLabel = UILabel()
    private let manager: ConfigManager
    private let secretStore = KeychainSecretStore(accessGroup: AppGroup.keychainAccessGroup)

    init() {
        let fallback = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = AppGroup.containerURL() ?? fallback
        self.manager = ConfigManager(store: FileConfigStore(directory: directory))
        super.init(nibName: nil, bundle: nil)
        title = "灵犀设置"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        loadConfiguration()
    }

    private func setupUI() {
        view.backgroundColor = .systemGroupedBackground

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        endpointField.placeholder = "https://api.example.com/v1/chat/completions"
        modelField.placeholder = "模型名称"
        apiKeyField.placeholder = "API Key（留空并保存可清除）"
        apiKeyField.isSecureTextEntry = true
        for field in [endpointField, modelField, apiKeyField] {
            field.borderStyle = .roundedRect
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.font = .systemFont(ofSize: 14)
            field.heightAnchor.constraint(equalToConstant: 40).isActive = true
        }

        stack.addArrangedSubview(labeledField(title: "Endpoint", field: endpointField))
        stack.addArrangedSubview(labeledField(title: "模型", field: modelField))
        stack.addArrangedSubview(labeledField(title: "API Key", field: apiKeyField))
        stack.addArrangedSubview(labeledSwitch(title: "清除已存密钥", control: clearKeySwitch))
        stack.addArrangedSubview(labeledSwitch(title: "敏感字段模式", control: privacySwitch))
        stack.addArrangedSubview(labeledSwitch(title: "云端 AI", control: cloudSwitch))

        let saveButton = UIButton(type: .system)
        saveButton.setTitle("保存配置", for: .normal)
        saveButton.titleLabel?.font = .boldSystemFont(ofSize: 16)
        saveButton.addTarget(self, action: #selector(saveConfiguration), for: .touchUpInside)
        stack.addArrangedSubview(saveButton)

        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textColor = .secondaryLabel
        stack.addArrangedSubview(statusLabel)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20)
        ])
    }

    private func labeledField(title: String, field: UITextField) -> UIStackView {
        let row = UIStackView()
        row.axis = .vertical
        row.spacing = 6

        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabel

        row.addArrangedSubview(label)
        row.addArrangedSubview(field)
        return row
    }

    private func labeledSwitch(title: String, control: UISwitch) -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 12

        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 14)

        row.addArrangedSubview(label)
        row.addArrangedSubview(control)
        return row
    }

    private func loadConfiguration() {
        Task { [weak self] in
            guard let self else { return }
            let configuration = try? await self.manager.load()
            let ai = configuration?.ai ?? AIConfiguration()
            let hasKey = self.secretStore.secret(forAccount: Self.keychainAccount(ai)) != nil
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.endpointField.text = ai.endpointURL
                self.modelField.text = ai.model
                self.apiKeyField.text = nil
                self.apiKeyField.placeholder = hasKey ? "已保存，留空保持不变" : "API Key（留空表示清除）"
                self.cloudSwitch.isOn = ai.cloudEnabled
                self.privacySwitch.isOn = configuration?.privacy.privacyModeEnabled ?? false
                self.statusLabel.text = Self.modeDescription(configuration: ai, secrets: self.secretStore)
            }
        }
    }

    @objc private func saveConfiguration() {
        let trimmed = (endpointField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = trimmed.isEmpty ? nil : trimmed
        let model = modelField.text ?? ""
        let cloudEnabled = cloudSwitch.isOn
        let keyFieldText = apiKeyField.text
        let typedKey = keyFieldText ?? ""
        let shouldClearKey = clearKeySwitch.isOn

        Task { [weak self] in
            guard let self else { return }
            do {
                let configuration = try await self.manager.load()
                if shouldClearKey {
                    self.secretStore.setSecret(nil, forAccount: Self.keychainAccount(configuration.ai))
                } else if !typedKey.isEmpty {
                    self.secretStore.setSecret(typedKey, forAccount: Self.keychainAccount(configuration.ai))
                }
                _ = try await self.manager.updateAI(
                    endpointURL: endpoint,
                    model: model,
                    apiKeyEnvironmentVariable: configuration.ai.apiKeyEnvironmentVariable ?? "INPUT_METHOD_AI_API_KEY",
                    cloudEnabled: cloudEnabled
                )
                let updated = try await self.manager.updatePrivacy(privacyModeEnabled: self.privacySwitch.isOn)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.apiKeyField.text = nil
                    self.clearKeySwitch.isOn = false
                    self.statusLabel.text = "已保存 · \(Self.modeDescription(configuration: updated.ai, secrets: self.secretStore))"
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.statusLabel.text = "保存失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private static func keychainAccount(_ ai: AIConfiguration) -> String {
        let name = ai.apiKeyEnvironmentVariable?.trimmingCharacters(in: .whitespacesAndNewlines)
        return name?.isEmpty == false ? name! : "INPUT_METHOD_AI_API_KEY"
    }

    private static func modeDescription(
        configuration: AIConfiguration,
        secrets: any SecretStoring
    ) -> String {
        AIServiceFactory.isConfigured(configuration: configuration, secrets: secrets)
            ? "真实 AI 已就绪"
            : "当前为 Mock 模式"
    }
}
