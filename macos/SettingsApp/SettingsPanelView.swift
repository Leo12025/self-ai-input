import AppKit

final class SettingsPanelView: NSView {
    private let endpointField = NSTextField(string: "")
    private let modelField = NSTextField(string: "")
    private let apiKeyField = NSSecureTextField(string: "")
    private let clearKeyCheckbox = NSButton(checkboxWithTitle: "清除已存密钥", target: nil, action: nil)
    private let privacyCheckbox = NSButton(checkboxWithTitle: "敏感字段模式", target: nil, action: nil)
    private let cloudCheckbox = NSButton(checkboxWithTitle: "启用云端 AI", target: nil, action: nil)
    private let statusLabel = NSTextField(labelWithString: "")
    private let manager: ConfigManager
    private let secretStore = KeychainSecretStore()

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("InputMethodProduct", isDirectory: true)
        self.manager = ConfigManager(store: FileConfigStore(directory: directory))
        super.init(frame: NSRect(x: 0, y: 0, width: 520, height: 230))
        setupUI()
        loadConfiguration()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        endpointField.placeholderString = "https://api.example.com/v1/chat/completions"
        modelField.placeholderString = "模型名称"
        apiKeyField.placeholderString = "API Key（留空并保存可清除）"
        for field in [endpointField, modelField, apiKeyField] {
            field.font = .systemFont(ofSize: 13)
        }

        stack.addArrangedSubview(row(title: "AI Endpoint", field: endpointField))
        stack.addArrangedSubview(row(title: "模型", field: modelField))
        stack.addArrangedSubview(row(title: "API Key", field: apiKeyField))
        stack.addArrangedSubview(clearKeyCheckbox)
        stack.addArrangedSubview(privacyCheckbox)
        stack.addArrangedSubview(cloudCheckbox)

        let saveButton = NSButton(title: "保存配置", target: self, action: #selector(saveConfiguration))
        saveButton.bezelStyle = .rounded
        stack.addArrangedSubview(saveButton)

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        stack.addArrangedSubview(statusLabel)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16)
        ])
    }

    private func row(title: String, field: NSTextField) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        row.alignment = .centerY

        let label = NSTextField(labelWithString: title)
        label.alignment = .right
        label.widthAnchor.constraint(equalToConstant: 100).isActive = true
        field.widthAnchor.constraint(equalToConstant: 340).isActive = true

        row.addArrangedSubview(label)
        row.addArrangedSubview(field)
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
                self.endpointField.stringValue = ai.endpointURL ?? ""
                self.modelField.stringValue = ai.model
                self.apiKeyField.stringValue = ""
                self.apiKeyField.placeholderString = hasKey ? "已保存，留空保持不变" : "API Key（留空表示清除）"
                self.cloudCheckbox.state = ai.cloudEnabled ? .on : .off
                self.privacyCheckbox.state = configuration?.privacy.privacyModeEnabled == true ? .on : .off
                self.statusLabel.stringValue = Self.modeDescription(configuration: ai, secrets: self.secretStore)
            }
        }
    }

    @objc private func saveConfiguration() {
        let rawEndpoint = endpointField.stringValue
        let endpoint = rawEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let endpointValue = endpoint.isEmpty ? nil : endpoint
        let model = modelField.stringValue
        let keyFieldText = apiKeyField.stringValue
        let shouldClearKey = clearKeyCheckbox.state == .on
        let cloudEnabled = cloudCheckbox.state == .on

        Task { [weak self] in
            guard let self else { return }
            do {
                let configuration = try await self.manager.load()
                if shouldClearKey {
                    self.secretStore.setSecret(nil, forAccount: Self.keychainAccount(configuration.ai))
                } else if !keyFieldText.isEmpty {
                    self.secretStore.setSecret(keyFieldText, forAccount: Self.keychainAccount(configuration.ai))
                }
                _ = try await self.manager.updateAI(
                    endpointURL: endpointValue,
                    model: model,
                    apiKeyEnvironmentVariable: configuration.ai.apiKeyEnvironmentVariable ?? "INPUT_METHOD_AI_API_KEY",
                    cloudEnabled: cloudEnabled
                )
                let updated = try await self.manager.updatePrivacy(privacyModeEnabled: self.privacyCheckbox.state == .on)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.apiKeyField.stringValue = ""
                    self.clearKeyCheckbox.state = .off
                    self.statusLabel.stringValue = "已保存 · \(Self.modeDescription(configuration: updated.ai, secrets: self.secretStore))"
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.statusLabel.stringValue = "保存失败：\(error.localizedDescription)"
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
