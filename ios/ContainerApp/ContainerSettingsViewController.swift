import UIKit

public final class ContainerSettingsViewController: UIViewController {
    private let endpointField = UITextField()
    private let modelField = UITextField()
    private let keyEnvField = UITextField()
    private let cloudSwitch = UISwitch()
    private let statusLabel = UILabel()
    private let manager: ConfigManager

    init() {
        let fallback = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = AppGroup.containerURL() ?? fallback
        self.manager = ConfigManager(store: FileConfigStore(directory: directory))
        super.init(nibName: nil, bundle: nil)
        title = "输入法设置"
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
        keyEnvField.placeholder = "INPUT_METHOD_AI_API_KEY"
        for field in [endpointField, modelField, keyEnvField] {
            field.borderStyle = .roundedRect
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.font = .systemFont(ofSize: 14)
            field.heightAnchor.constraint(equalToConstant: 40).isActive = true
        }

        stack.addArrangedSubview(labeledField(title: "Endpoint", field: endpointField))
        stack.addArrangedSubview(labeledField(title: "模型", field: modelField))
        stack.addArrangedSubview(labeledField(title: "密钥变量", field: keyEnvField))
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
            let configuration = try? await self?.manager.load()
            let ai = configuration?.ai ?? AIConfiguration()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.endpointField.text = ai.endpointURL
                self.modelField.text = ai.model
                self.keyEnvField.text = ai.apiKeyEnvironmentVariable
                self.cloudSwitch.isOn = ai.cloudEnabled
                self.statusLabel.text = "配置已从本地加载"
            }
        }
    }

    @objc private func saveConfiguration() {
        let rawEndpoint = endpointField.text ?? ""
        let trimmed = rawEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = trimmed.isEmpty ? nil : trimmed
        let model = modelField.text ?? ""
        let keyEnvironment = keyEnvField.text ?? ""
        let cloudEnabled = cloudSwitch.isOn

        Task { [weak self] in
            do {
                _ = try await self?.manager.updateAI(
                    endpointURL: endpoint,
                    model: model,
                    apiKeyEnvironmentVariable: keyEnvironment,
                    cloudEnabled: cloudEnabled
                )
                DispatchQueue.main.async { [weak self] in
                    self?.statusLabel.text = "配置已保存到共享容器"
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.statusLabel.text = "保存失败：\(error.localizedDescription)"
                }
            }
        }
    }
}
