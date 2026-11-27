import AppKit

final class SettingsPanelView: NSView {
    private let endpointField = NSTextField(string: "")
    private let modelField = NSTextField(string: "")
    private let keyEnvField = NSTextField(string: "")
    private let cloudCheckbox = NSButton(checkboxWithTitle: "启用云端 AI", target: nil, action: nil)
    private let statusLabel = NSTextField(labelWithString: "")
    private let manager: ConfigManager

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
        keyEnvField.placeholderString = "INPUT_METHOD_AI_API_KEY"
        for field in [endpointField, modelField, keyEnvField] {
            field.font = .systemFont(ofSize: 13)
        }

        stack.addArrangedSubview(row(title: "AI Endpoint", field: endpointField))
        stack.addArrangedSubview(row(title: "模型", field: modelField))
        stack.addArrangedSubview(row(title: "密钥环境变量", field: keyEnvField))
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
            let configuration = try? await self?.manager.load()
            let ai = configuration?.ai ?? AIConfiguration()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.endpointField.stringValue = ai.endpointURL ?? ""
                self.modelField.stringValue = ai.model
                self.keyEnvField.stringValue = ai.apiKeyEnvironmentVariable ?? ""
                self.cloudCheckbox.state = ai.cloudEnabled ? .on : .off
                self.statusLabel.stringValue = "配置从本地加载"
            }
        }
    }

    @objc private func saveConfiguration() {
        let rawEndpoint = endpointField.stringValue
        let endpoint = rawEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let endpointValue = endpoint.isEmpty ? nil : endpoint
        let model = modelField.stringValue
        let keyEnvironment = keyEnvField.stringValue
        let cloudEnabled = cloudCheckbox.state == .on

        Task { [weak self] in
            do {
                _ = try await self?.manager.updateAI(
                    endpointURL: endpointValue,
                    model: model,
                    apiKeyEnvironmentVariable: keyEnvironment,
                    cloudEnabled: cloudEnabled
                )
                DispatchQueue.main.async { [weak self] in
                    self?.statusLabel.stringValue = "已保存到本地配置"
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.statusLabel.stringValue = "保存失败：\(error.localizedDescription)"
                }
            }
        }
    }
}
