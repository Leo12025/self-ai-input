import UIKit
import UniformTypeIdentifiers

// MARK: - 通用表单模型与控件

private struct FormSection {
    let title: String?
    let footer: String?
    var rows: [FormRow]

    init(title: String? = nil, footer: String? = nil, rows: [FormRow] = []) {
        self.title = title
        self.footer = footer
        self.rows = rows
    }
}

private enum FormRow {
    case value(title: String, detail: String)
    case toggle(title: String, detail: String?, value: Bool, onChange: (Bool) -> Void)
    case text(title: String, placeholder: String?, value: String, onChange: (String) -> Void)
    case action(title: String, detail: String?, destructive: Bool, handler: () -> Void)
    case detail(title: String, detail: String?, handler: () -> Void)
    case slider(
        title: String,
        value: Double,
        minimum: Double,
        maximum: Double,
        step: Double?,
        formatter: (Double) -> String,
        onChange: (Double) -> Void
    )
    case picker(title: String, detail: String?, options: [String], selected: Int, onChange: (Int) -> Void)
}

private final class FormToggleCell: UITableViewCell {
    let toggle = UISwitch()
    var onChange: ((Bool) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .subtitle, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        contentView.addSubview(toggle)
        toggle.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            toggle.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            toggle.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
        toggle.addTarget(self, action: #selector(valueChanged), for: .valueChanged)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        onChange = nil
    }

    @objc private func valueChanged() {
        onChange?(toggle.isOn)
    }
}

private final class FormTextFieldCell: UITableViewCell, UITextFieldDelegate {
    let titleLabel = UILabel()
    let field = UITextField()
    var onChange: ((String) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        titleLabel.font = .systemFont(ofSize: 14)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        field.borderStyle = .roundedRect
        field.font = .systemFont(ofSize: 14)
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.returnKeyType = .done
        field.delegate = self

        contentView.addSubview(titleLabel)
        contentView.addSubview(field)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        field.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: contentView.centerXAnchor, constant: -8),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: contentView.centerXAnchor, constant: -40),
            field.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            field.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            field.heightAnchor.constraint(equalToConstant: 34)
        ])
        field.addTarget(self, action: #selector(valueChanged), for: .editingChanged)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        onChange = nil
    }

    @objc private func valueChanged() {
        onChange?(field.text ?? "")
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

private final class FormSliderCell: UITableViewCell {
    let titleLabel = UILabel()
    let valueLabel = UILabel()
    let slider = UISlider()
    var onChange: ((Double) -> Void)?
    var formatter: ((Double) -> String)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        titleLabel.font = .systemFont(ofSize: 14)
        valueLabel.font = .systemFont(ofSize: 12)
        valueLabel.textColor = .secondaryLabel
        valueLabel.textAlignment = .right

        contentView.addSubview(titleLabel)
        contentView.addSubview(valueLabel)
        contentView.addSubview(slider)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        slider.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            valueLabel.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            valueLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            valueLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
            slider.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            slider.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            slider.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            slider.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
        slider.addTarget(self, action: #selector(valueChanged), for: .valueChanged)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        onChange = nil
        formatter = nil
    }

    @objc private func valueChanged() {
        let value = Double(slider.value)
        valueLabel.text = formatter?(value) ?? String(format: "%.2f", value)
        onChange?(value)
    }
}

private final class FormSubtitleCell: UITableViewCell {
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .subtitle, reuseIdentifier: reuseIdentifier)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class SelectionViewController: UITableViewController {
    private let options: [String]
    private let selected: Int
    private let onSelect: (Int) -> Void

    init(title: String, options: [String], selected: Int, onSelect: @escaping (Int) -> Void) {
        self.options = options
        self.selected = selected
        self.onSelect = onSelect
        super.init(style: .insetGrouped)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "option")
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        options.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "option", for: indexPath)
        cell.textLabel?.text = options[indexPath.row]
        cell.accessoryType = indexPath.row == selected ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onSelect(indexPath.row)
        navigationController?.popViewController(animated: true)
    }
}

private protocol ConfigurationConsumer: AnyObject {
    var configuration: InputConfiguration { get set }
    var onConfigurationChanged: ((InputConfiguration) -> Void)? { get set }
}

private class FormViewController: UIViewController, ConfigurationConsumer, UITableViewDataSource, UITableViewDelegate {
    let manager: ConfigManager
    var configuration: InputConfiguration
    var onConfigurationChanged: ((InputConfiguration) -> Void)?

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let statusLabel = UILabel()
    private var sections: [FormSection] = []
    private var isFormLoaded = false

    init(title: String, manager: ConfigManager, configuration: InputConfiguration) {
        self.manager = manager
        self.configuration = configuration
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done,
            target: self,
            action: #selector(done)
        )

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(FormToggleCell.self, forCellReuseIdentifier: "toggle")
        tableView.register(FormTextFieldCell.self, forCellReuseIdentifier: "text")
        tableView.register(FormSliderCell.self, forCellReuseIdentifier: "slider")
        tableView.register(FormSubtitleCell.self, forCellReuseIdentifier: "plain")
        view.addSubview(tableView)

        let footer = UIView(frame: CGRect(x: 0, y: 0, width: 0, height: 64))
        statusLabel.numberOfLines = 0
        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(statusLabel)
        NSLayoutConstraint.activate([
            statusLabel.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -20),
            statusLabel.centerYAnchor.constraint(equalTo: footer.centerYAnchor)
        ])
        tableView.tableFooterView = footer

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        isFormLoaded = true
        reloadForm()
    }

    @objc private func done() {
        dismiss(animated: true, completion: nil)
    }

    func setSections(_ sections: [FormSection]) {
        self.sections = sections
        reloadForm()
    }

    private func reloadForm() {
        if isFormLoaded { tableView.reloadData() }
    }

    func setStatus(_ message: String) {
        statusLabel.text = message
    }

    func presentMessage(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let alert = UIAlertController(title: "灵犀", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好的", style: .default))
            self.present(alert, animated: true)
        }
    }

    /// 统一执行写操作；成功后以 ConfigManager 中的最新值回写 UI 与父页面。
    func run(_ operation: @escaping () async throws -> Void, success: String = "已保存") {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await operation()
                ConfigDidChangeNotification.postCrossProcess()
                let updated = await self.manager.current()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.configuration = updated
                    self.onConfigurationChanged?(updated)
                    self.setStatus(success)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.setStatus("保存失败：\(error.localizedDescription)")
                }
            }
        }
    }

    func persist(_ configuration: InputConfiguration, success: String = "已保存", reload: Bool = false) {
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.save(configuration)
            if reload { _ = try? await self.manager.load(forceRefresh: true) }
        }, success: success)
    }

    func presentChild<T: UIViewController & ConfigurationConsumer>(
        _ child: T,
        onUpdated: @escaping (InputConfiguration) -> Void
    ) {
        child.onConfigurationChanged = { [weak self] updated in
            guard let self else { return }
            self.configuration = updated
            self.reloadFromConfiguration()
            onUpdated(updated)
        }
        present(UINavigationController(rootViewController: child), animated: true)
    }

    /// 子类覆盖：当配置由子页面更新后重建草稿与列表。
    func reloadFromConfiguration() {}

    private func showPicker(title: String, options: [String], selected: Int, onChange: @escaping (Int) -> Void) {
        let controller = SelectionViewController(
            title: title,
            options: options,
            selected: selected,
            onSelect: { [weak self] index in
                onChange(index)
                self?.navigationController?.popViewController(animated: true)
            }
        )
        if let navigationController {
            navigationController.pushViewController(controller, animated: true)
        } else {
            present(UINavigationController(rootViewController: controller), animated: true)
        }
    }

    // MARK: - Table

    func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].rows.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].title
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        sections[section].footer
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = sections[indexPath.section].rows[indexPath.row]
        switch row {
        case .value(let title, let detail):
            let cell = tableView.dequeueReusableCell(withIdentifier: "plain", for: indexPath)
            cell.textLabel?.text = title
            cell.detailTextLabel?.text = detail
            cell.accessoryType = .none
            cell.selectionStyle = .none
            cell.textLabel?.textColor = .label
            return cell

        case .toggle(let title, let detail, let value, let onChange):
            let cell = tableView.dequeueReusableCell(withIdentifier: "toggle", for: indexPath) as! FormToggleCell
            cell.textLabel?.text = title
            cell.detailTextLabel?.text = detail
            cell.toggle.isOn = value
            cell.onChange = onChange
            return cell

        case .text(let title, let placeholder, let value, let onChange):
            let cell = tableView.dequeueReusableCell(withIdentifier: "text", for: indexPath) as! FormTextFieldCell
            cell.titleLabel.text = title
            cell.field.placeholder = placeholder
            cell.field.text = value
            cell.onChange = onChange
            return cell

        case .action(let title, let detail, let destructive, let handler):
            let cell = tableView.dequeueReusableCell(withIdentifier: "plain", for: indexPath)
            cell.textLabel?.text = title
            cell.detailTextLabel?.text = detail
            cell.selectionStyle = .default
            cell.accessoryType = .none
            cell.textLabel?.textColor = destructive ? .systemRed : .label
            cell.tag = indexPath.section * 1000 + indexPath.row
            cell.accessoryView = nil
            objc_setAssociatedObject(cell, &FormActionHandlerKey, handler, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return cell

        case .detail(let title, let detail, let handler):
            let cell = tableView.dequeueReusableCell(withIdentifier: "plain", for: indexPath)
            cell.textLabel?.text = title
            cell.detailTextLabel?.text = detail
            cell.selectionStyle = .default
            cell.accessoryType = .disclosureIndicator
            cell.textLabel?.textColor = .label
            objc_setAssociatedObject(cell, &FormActionHandlerKey, handler, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return cell

        case .slider(let title, let value, let minimum, let maximum, let step, let formatter, let onChange):
            let cell = tableView.dequeueReusableCell(withIdentifier: "slider", for: indexPath) as! FormSliderCell
            cell.titleLabel.text = title
            cell.slider.minimumValue = Float(minimum)
            cell.slider.maximumValue = Float(maximum)
            if let step { cell.slider.setValue(Float(step * round(value / step)), animated: false) }
            cell.slider.value = Float(value)
            cell.formatter = formatter
            cell.valueLabel.text = formatter(value)
            cell.onChange = onChange
            return cell

        case .picker(let title, let detail, let options, let selected, let onChange):
            let cell = tableView.dequeueReusableCell(withIdentifier: "plain", for: indexPath)
            cell.textLabel?.text = title
            cell.detailTextLabel?.text = options.indices.contains(selected) ? options[selected] : detail
            cell.selectionStyle = .default
            cell.accessoryType = .disclosureIndicator
            cell.textLabel?.textColor = .label
            objc_setAssociatedObject(cell, &FormActionHandlerKey, { [weak self] in
                self?.showPicker(title: title, options: options, selected: selected, onChange: onChange)
            }, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return cell
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = sections[indexPath.section].rows[indexPath.row]
        let handler: (() -> Void)?
        switch row {
        case .action, .detail, .picker:
            handler = objc_getAssociatedObject(tableView.cellForRow(at: indexPath) as Any, &FormActionHandlerKey) as? () -> Void
        default:
            handler = nil
        }
        handler?()
    }
}

private var FormActionHandlerKey: UInt8 = 0

// MARK: - 文本粘贴页

private final class TextPasteViewController: UIViewController {
    private let textView = UITextView()
    private let onImport: (String) -> Void

    init(title: String, onImport: @escaping (String) -> Void) {
        self.onImport = onImport
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "导入",
            style: .done,
            target: self,
            action: #selector(importText)
        )

        let hint = UILabel()
        hint.text = "粘贴导出的文本后点击“导入”。"
        hint.font = .systemFont(ofSize: 13)
        hint.textColor = .secondaryLabel

        textView.font = .systemFont(ofSize: 14)
        textView.layer.cornerRadius = 8
        textView.layer.borderColor = UIColor.separator.cgColor
        textView.layer.borderWidth = 1

        let stack = UIStackView(arrangedSubviews: [hint, textView])
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20)
        ])
    }

    @objc private func importText() {
        onImport(textView.text)
        dismiss(animated: true, completion: nil)
    }
}

// MARK: - 首次使用引导

private final class OnboardingViewController: UIViewController {
    var onFinish: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "完成",
            style: .done,
            target: self,
            action: #selector(finish)
        )

        let title = UILabel()
        title.text = "欢迎使用灵犀输入法"
        title.font = .boldSystemFont(ofSize: 24)

        let body = UILabel()
        body.numberOfLines = 0
        body.font = .systemFont(ofSize: 15)
        body.text = """
        1. 打开 iOS「设置」→「通用」→「键盘」→「键盘」→「添加新键盘」，选择「灵犀」。

        2. 在键盘列表中选择「灵犀」，打开「允许完全访问」。

        “允许完全访问”表示键盘可以与本 App 共享同一份配置，并可使用云端 AI、云词库等需要网络的能力。不开启时仍可使用本地输入与本地词库，但云端能力不可用。

        本页不检测完全访问状态；实际状态由键盘扩展自己判断。
        """

        let openSettingsButton = UIButton(type: .system)
        openSettingsButton.setTitle("前往系统设置", for: .normal)
        openSettingsButton.titleLabel?.font = .boldSystemFont(ofSize: 16)
        openSettingsButton.addTarget(self, action: #selector(openSystemSettings), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [title, body, openSettingsButton])
        stack.axis = .vertical
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 28),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -24),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -48)
        ])
    }

    @objc private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString),
              UIApplication.shared.canOpenURL(url) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    @objc private func finish() {
        onFinish?()
        dismiss(animated: true, completion: nil)
    }
}

// MARK: - 容器根设置页

public final class ContainerSettingsViewController: UIViewController, UIDocumentPickerDelegate {
    private static let onboardingShownKey = "inputmethod.onboarding.shown"

    private let manager: ConfigManager
    private let sessionContextStore: SessionContextStore
    private let userDictionaryStore: UserDictionaryStore
    private let secretStore = KeychainSecretStore(accessGroup: AppGroup.keychainAccessGroup)
    private let form: FormViewController

    private var configuration = InputConfiguration.default
    private var configurationLoaded = false
    private var pendingDeepLink: SettingsDeepLink?

    init() {
        let fallback = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = AppGroup.containerURL() ?? fallback
        let sessionStore = SessionContextStore()
        let store = FileConfigStore(directory: directory)
        self.sessionContextStore = sessionStore
        self.manager = ConfigManager(store: store, sessionContextStore: sessionStore)
        self.userDictionaryStore = UserDictionaryStore(directory: directory)
        self.form = FormViewController(title: "灵犀设置", manager: self.manager, configuration: .default)
        super.init(nibName: nil, bundle: nil)
        title = "灵犀设置"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        addChild(form)
        view.addSubview(form.view)
        form.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            form.view.topAnchor.constraint(equalTo: view.topAnchor),
            form.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            form.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            form.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        form.didMove(toParent: self)
        form.onConfigurationChanged = { [weak self] updated in
            guard let self else { return }
            self.configuration = updated
            self.form.configuration = updated
            self.rebuildSections()
        }
        rebuildSections()
        loadConfiguration()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !UserDefaults.standard.bool(forKey: Self.onboardingShownKey) else { return }
        UserDefaults.standard.set(true, forKey: Self.onboardingShownKey)
        showOnboarding()
    }

    /// 由 ContainerApp.onOpenURL 调用；配置尚未加载时先缓存，加载完成后再路由。
    public func apply(deepLink: SettingsDeepLink) {
        pendingDeepLink = deepLink
        guard configurationLoaded else { return }
        let link = deepLink
        pendingDeepLink = nil
        route(link)
    }

    // MARK: - 配置加载与表单

    private func loadConfiguration() {
        Task { [weak self] in
            guard let self else { return }
            let loaded = (try? await self.manager.load(forceRefresh: true)) ?? InputConfiguration.default
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.configuration = loaded
                self.form.configuration = loaded
                self.configurationLoaded = true
                self.rebuildSections()
                if let link = self.pendingDeepLink {
                    self.pendingDeepLink = nil
                    self.route(link)
                }
            }
        }
    }

    private func rebuildSections() {
        let ai = configuration.ai
        let privacy = configuration.privacy
        let activeName = ai.providers.first { $0.id == ai.activeProviderID }?.name
        let providerSummary = activeName.map { "当前：\($0)" } ?? "legacy 端点"
        let keyAccount = ai.apiKeyEnvironmentVariable ?? "INPUT_METHOD_AI_API_KEY"
        let hasKey = secretStore.secret(forAccount: keyAccount) != nil

        form.setSections([
            FormSection(title: "开始使用", rows: [
                .detail(
                    title: "首次使用与启用指南",
                    detail: "添加键盘、允许完全访问说明",
                    handler: { [weak self] in self?.showOnboarding() }
                )
            ]),
            FormSection(title: "AI 与隐私", footer: "密钥保存在 Keychain，通过 App Group 共享给键盘。", rows: [
                .detail(
                    title: "AI 助手与提供方",
                    detail: providerSummary,
                    handler: { [weak self] in
                        guard let self else { return }
                        self.presentSettings(AISettingsViewController(
                            title: "AI 设置",
                            manager: self.manager,
                            configuration: self.configuration,
                            sessionContextStore: self.sessionContextStore
                        ))
                    }
                ),
                .detail(
                    title: "旧版 API 配置（Keychain）",
                    detail: hasKey ? "已保存 API Key · \(keyAccount)" : "未保存 API Key",
                    handler: { [weak self] in
                        guard let self else { return }
                        self.presentSettings(LegacyAISettingsViewController(
                            title: "旧版 API 配置",
                            manager: self.manager,
                            configuration: self.configuration,
                            secretStore: self.secretStore
                        ))
                    }
                ),
                .detail(
                    title: "隐私与会话上下文",
                    detail: privacy.privacyModeEnabled ? "敏感字段模式已开启" : "敏感字段模式已关闭",
                    handler: { [weak self] in
                        guard let self else { return }
                        self.presentSettings(PrivacySettingsViewController(
                            title: "隐私设置",
                            manager: self.manager,
                            configuration: self.configuration,
                            sessionContextStore: self.sessionContextStore
                        ))
                    }
                )
            ]),
            FormSection(title: "输入内容", rows: [
                .picker(
                    title: "输入方案",
                    detail: "全拼 / 双拼（微软风格）/ 五笔；保存后键盘立即生效",
                    options: InputScheme.allCases.map(\.title),
                    selected: InputScheme.allCases.firstIndex(of: configuration.inputScheme) ?? 0,
                    onChange: { [weak self] index in
                        guard let self, InputScheme.allCases.indices.contains(index) else { return }
                        var updated = self.configuration
                        updated.inputScheme = InputScheme.allCases[index]
                        self.form.persist(updated, success: "输入方案已保存", reload: true)
                    }
                ),
                .detail(
                    title: "语音与 OCR 多模态",
                    detail: configuration.multimodal.enabled
                        ? "已开启 · \(configuration.multimodal.localeIdentifier ?? "跟随系统")"
                        : "已关闭",
                    handler: { [weak self] in
                        guard let self else { return }
                        let controller = MultimodalViewController(
                            manager: self.manager,
                            configuration: self.configuration,
                            sessionContextStore: self.sessionContextStore
                        )
                        controller.onConfigurationChanged = { [weak self] updated in
                            guard let self else { return }
                            self.configuration = updated
                            self.form.configuration = updated
                            self.rebuildSections()
                        }
                        self.present(UINavigationController(rootViewController: controller), animated: true)
                        self.form.setStatus("已打开语音与 OCR 多模态")
                    }
                ),
                .detail(
                    title: "效率看板",
                    detail: "本地统计 · 打字速度 / AI 节省时间 / TOP 短语",
                    handler: { [weak self] in
                        guard let self else { return }
                        let controller = EfficiencyDashboardViewController()
                        self.present(UINavigationController(rootViewController: controller), animated: true)
                        self.form.setStatus("已打开效率看板")
                    }
                ),
                .detail(
                    title: "短语前缀与自定义变量",
                    detail: configuration.phrasePrefix.isEmpty ? "未设置前缀" : "前缀 \(configuration.phrasePrefix)",
                    handler: { [weak self] in
                        guard let self else { return }
                        self.presentSettings(PhraseVariablesViewController(
                            title: "前缀与变量",
                            manager: self.manager,
                            configuration: self.configuration
                        ))
                    }
                ),
                .detail(
                    title: "短语管理",
                    detail: "\(configuration.phrases.count) 条 · 支持导入与搜索",
                    handler: { [weak self] in
                        guard let self else { return }
                        let list = PhraseListViewController(
                            manager: self.manager,
                            configuration: self.configuration
                        )
                        self.presentSettings(list)
                    }
                ),
                .detail(
                    title: "脚本管理",
                    detail: "\(configuration.scripts.count) 个脚本",
                    handler: { [weak self] in
                        guard let self else { return }
                        self.presentSettings(ScriptListViewController(
                            manager: self.manager,
                            configuration: self.configuration
                        ))
                    }
                ),
                .detail(
                    title: "场景配置",
                    detail: "\(configuration.sceneProfiles.count) 条规则 · App ID / 短语组 / 语气 / AI 命令",
                    handler: { [weak self] in
                        guard let self else { return }
                        self.presentSettings(SceneProfileListViewController(
                            manager: self.manager,
                            configuration: self.configuration
                        ))
                    }
                )
            ]),
            FormSection(title: "词库与手势", rows: [
                .detail(
                    title: "词库设置",
                    detail: "云词库\(configuration.cloudDictionary.enabled ? "开" : "关") · 学习\(configuration.userDictionary.learningEnabled ? "开" : "关")",
                    handler: { [weak self] in
                        guard let self else { return }
                        self.presentSettings(DictionarySettingsViewController(
                            title: "词库设置",
                            manager: self.manager,
                            configuration: self.configuration,
                            userDictionaryStore: self.userDictionaryStore
                        ))
                    }
                ),
                .detail(
                    title: "手势与反馈",
                    detail: String(format: "长按 %.2f 秒", configuration.gesture.longPressThreshold),
                    handler: { [weak self] in
                        guard let self else { return }
                        self.presentSettings(GestureSettingsViewController(
                            title: "手势设置",
                            manager: self.manager,
                            configuration: self.configuration
                        ))
                    }
                )
            ]),
            FormSection(title: "配置", footer: "导入会覆盖共享容器中的配置；键盘在下次唤起时读取最新配置。", rows: [
                .action(title: "导出配置 JSON", detail: "通过分享面板保存完整配置", destructive: false, handler: { [weak self] in self?.exportJSON() }),
                .action(title: "导入配置 JSON", detail: "从文件或粘贴文本导入", destructive: false, handler: { [weak self] in self?.importJSON() }),
                .action(title: "保存并重载配置", detail: "保存当前设置并刷新容器缓存", destructive: false, handler: { [weak self] in
                    guard let self else { return }
                    self.form.persist(self.configuration, success: "已保存并重载配置 · 键盘下次唤起时生效", reload: true)
                })
            ])
        ])
    }

    private func presentSettings<T: UIViewController & ConfigurationConsumer>(_ controller: T) {
        controller.onConfigurationChanged = { [weak self] updated in
            guard let self else { return }
            self.configuration = updated
            self.form.configuration = updated
            self.rebuildSections()
        }
        present(UINavigationController(rootViewController: controller), animated: true)
    }

    // MARK: - 引导与深链

    private func showOnboarding() {
        guard presentedViewController == nil else { return }
        let onboarding = OnboardingViewController()
        onboarding.onFinish = { [weak self] in
            UserDefaults.standard.set(true, forKey: ContainerSettingsViewController.onboardingShownKey)
            self?.form.setStatus("如需启用键盘，可随时从“首次使用与启用指南”再次查看。")
        }
        present(UINavigationController(rootViewController: onboarding), animated: true)
    }

    private func route(_ link: SettingsDeepLink) {
        switch link.action {
        case .openSettings:
            form.setStatus("已打开灵犀设置")
        case .askAI:
            presentSettings(AISettingsViewController(
                title: "AI 设置",
                manager: manager,
                configuration: configuration,
                sessionContextStore: sessionContextStore
            ))
            form.setStatus("已定位到 AI 与提供方设置")
        case .privacyMode:
            presentSettings(PrivacySettingsViewController(
                title: "隐私设置",
                manager: manager,
                configuration: configuration,
                sessionContextStore: sessionContextStore
            ))
            form.setStatus("已定位到隐私与会话设置")
        case .script(let id):
            guard let script = configuration.scripts.first(where: { $0.id == id }) else {
                form.setStatus("未找到脚本：\(id)")
                presentMessage("未找到脚本（id: \(id)）")
                return
            }
            presentSettings(ScriptEditorViewController(
                title: script.name,
                manager: manager,
                configuration: configuration,
                script: script,
                isNew: false
            ))
            form.setStatus("已定位脚本：\(script.name)")
        }
    }

    private func presentMessage(_ message: String) {
        let alert = UIAlertController(title: "灵犀", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        present(alert, animated: true)
    }

    // MARK: - 配置导入导出

    private func exportJSON() {
        Task { [weak self] in
            guard let self else { return }
            do {
                let data = try await self.manager.exportJSON()
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("input-config.json")
                try data.write(to: url, options: .atomic)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                    activity.popoverPresentationController?.sourceView = self.form.view
                    self.present(activity, animated: true)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.form.setStatus("导出失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func importJSON() {
        let alert = UIAlertController(
            title: "导入配置 JSON",
            message: "选择文件，或粘贴完整配置 JSON 文本。导入会覆盖当前配置。",
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = "粘贴 JSON 文本"
            field.font = .systemFont(ofSize: 13)
        }
        alert.addAction(UIAlertAction(title: "选择文件", style: .default) { [weak self] _ in
            guard let self else { return }
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json], asCopy: true)
            picker.delegate = self
            self.present(picker, animated: true)
        })
        alert.addAction(UIAlertAction(title: "导入粘贴文本", style: .default) { [weak self] _ in
            guard let self, let text = alert.textFields?.first?.text else { return }
            guard let data = text.data(using: .utf8) else {
                self.form.setStatus("导入失败：文本无法编码")
                return
            }
            self.importJSONData(data)
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        do {
            let data = try Data(contentsOf: url)
            importJSONData(data)
        } catch {
            form.setStatus("导入失败：\(error.localizedDescription)")
        }
    }

    private func importJSONData(_ data: Data) {
        Task { [weak self] in
            guard let self else { return }
            do {
                let updated = try await self.manager.importJSON(data)
                ConfigDidChangeNotification.postCrossProcess()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.configuration = updated
                    self.form.configuration = updated
                    self.rebuildSections()
                    self.form.setStatus("配置已导入并生效")
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.form.setStatus("导入失败：\(error.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - 短语前缀与变量

private final class PhraseVariablesViewController: FormViewController {
    private var prefix = ""
    private var variables: [(key: String, value: String)] = []

    override func viewDidLoad() {
        prefix = configuration.phrasePrefix
        variables = configuration.customVariables.sorted { $0.key < $1.key }
            .map { (key: $0.key, value: $0.value) }
        super.viewDidLoad()
        rebuild()
    }

    override func reloadFromConfiguration() {
        prefix = configuration.phrasePrefix
        variables = configuration.customVariables.sorted { $0.key < $1.key }
            .map { (key: $0.key, value: $0.value) }
        rebuild()
    }

    private func rebuild() {
        var rows: [FormRow] = [
            .text(
                title: "触发前缀",
                placeholder: "例如 /",
                value: prefix,
                onChange: { [weak self] in self?.prefix = $0 }
            )
        ]
        for index in variables.indices {
            rows.append(.text(
                title: "变量名 \(index + 1)",
                placeholder: "name",
                value: variables[index].key,
                onChange: { [weak self] in self?.variables[index].key = $0 }
            ))
            rows.append(.text(
                title: "值 \(index + 1)",
                placeholder: "替换内容",
                value: variables[index].value,
                onChange: { [weak self] in self?.variables[index].value = $0 }
            ))
            rows.append(.action(
                title: "删除变量 \(variables[index].key.isEmpty ? "(未命名)" : variables[index].key)",
                detail: nil,
                destructive: true,
                handler: { [weak self] in
                    guard let self else { return }
                    self.variables.remove(at: index)
                    self.rebuild()
                }
            ))
        }
        rows.append(.action(
            title: "添加变量",
            detail: nil,
            destructive: false,
            handler: { [weak self] in
                guard let self else { return }
                self.variables.append((key: "", value: ""))
                self.rebuild()
            }
        ))
        rows.append(.action(
            title: "保存",
            detail: nil,
            destructive: false,
            handler: { [weak self] in self?.save() }
        ))
        rows.append(.action(
            title: "保存并重载配置",
            detail: nil,
            destructive: false,
            handler: { [weak self] in self?.save(reload: true) }
        ))

        let prefixRow = rows.removeFirst()
        let saveRows = Array(rows.suffix(2))
        let variableRows = Array(rows.dropLast(2))
        setSections([
            FormSection(title: "前缀", rows: [prefixRow]),
            FormSection(title: "自定义变量", footer: "变量名不能为空；重名变量以最后一个为准。", rows: variableRows),
            FormSection(rows: saveRows)
        ])
    }

    private func save(reload: Bool = false) {
        var dictionary: [String: String] = [:]
        for item in variables {
            let key = item.key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }
            dictionary[key] = item.value
        }
        let prefixValue = prefix
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.updatePhrasePrefix(prefixValue)
            _ = try await self.manager.updateCustomVariables(dictionary)
            if reload { _ = try? await self.manager.load(forceRefresh: true) }
        }, success: reload ? "已保存并重载配置" : "前缀与变量已保存")
    }
}

// MARK: - 短语管理

private extension PhraseImportFormat {
    var title: String {
        switch self {
        case .sogou: return "搜狗词库"
        case .rime: return "Rime custom_phrase"
        case .espanso: return "Espanso"
        case .raycast: return "Raycast Snippets"
        }
    }
}

private final class PhraseListViewController: UITableViewController, ConfigurationConsumer, UISearchBarDelegate, UIDocumentPickerDelegate {
    let manager: ConfigManager
    var configuration: InputConfiguration
    var onConfigurationChanged: ((InputConfiguration) -> Void)?

    private let searchBar = UISearchBar()
    private var searchText = ""
    private var pendingImportFormat: PhraseImportFormat = .sogou

    private var matchingPhrases: [Phrase] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = configuration.phrases
        guard !query.isEmpty else { return base }
        return base.filter {
            $0.keyword.lowercased().contains(query)
                || $0.expansion.lowercased().contains(query)
                || $0.group.lowercased().contains(query)
        }
    }

    private var groups: [(name: String, items: [Phrase])] {
        let grouped = Dictionary(grouping: matchingPhrases) { $0.group }
        return grouped.keys.sorted().map { (name: $0, items: grouped[$0]!) }
    }

    init(manager: ConfigManager, configuration: InputConfiguration) {
        self.manager = manager
        self.configuration = configuration
        super.init(style: .insetGrouped)
        self.title = "短语管理"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "phrase")
        searchBar.placeholder = "搜索缩写、内容或分组"
        searchBar.delegate = self
        searchBar.sizeToFit()
        tableView.tableHeaderView = searchBar
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addPhrase)),
            UIBarButtonItem(title: "导入", style: .plain, target: self, action: #selector(chooseImportFormat))
        ]
    }

    override func numberOfSections(in tableView: UITableView) -> Int { groups.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        groups[section].items.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        groups[section].name
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "phrase", for: indexPath)
        let phrase = groups[indexPath.section].items[indexPath.row]
        cell.textLabel?.text = phrase.isEnabled ? phrase.keyword : "\(phrase.keyword)（已停用）"
        cell.detailTextLabel?.text = phrase.expansion
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let phrase = groups[indexPath.section].items[indexPath.row]
        let editor = PhraseEditorViewController(
            title: "编辑短语",
            manager: manager,
            configuration: configuration,
            phrase: phrase,
            isNew: false
        )
        presentChild(editor) { [weak self] _ in
            self?.tableView.reloadData()
        }
    }

    override func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let phrase = groups[indexPath.section].items[indexPath.row]
        let action = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            guard let self else { completion(false); return }
            var phrases = self.configuration.phrases
            phrases.removeAll { $0.id == phrase.id }
            self.savePhrases(phrases)
            completion(true)
        }
        return UISwipeActionsConfiguration(actions: [action])
    }

    @objc func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        self.searchText = searchText
        tableView.reloadData()
    }

    @objc private func addPhrase() {
        let phrase = Phrase(keyword: "", expansion: "", group: "默认")
        let editor = PhraseEditorViewController(
            title: "新增短语",
            manager: manager,
            configuration: configuration,
            phrase: phrase,
            isNew: true
        )
        presentChild(editor) { [weak self] _ in
            self?.tableView.reloadData()
        }
    }

    @objc private func chooseImportFormat() {
        let sheet = UIAlertController(title: "导入短语", message: nil, preferredStyle: .actionSheet)
        for format in PhraseImportFormat.allCases {
            sheet.addAction(UIAlertAction(title: format.title, style: .default) { [weak self] _ in
                self?.pendingImportFormat = format
                self?.presentImportOptions(format: format)
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        sheet.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItems?.last
        present(sheet, animated: true)
    }

    private func presentImportOptions(format: PhraseImportFormat) {
        let alert = UIAlertController(
            title: format.title,
            message: "粘贴文本，或从文件导入。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "粘贴文本", style: .default) { [weak self] _ in
            guard let self else { return }
            let paste = TextPasteViewController(title: format.title) { [weak self] text in
                self?.handleImportedText(text, format: format)
            }
            self.present(UINavigationController(rootViewController: paste), animated: true)
        })
        alert.addAction(UIAlertAction(title: "选择文件", style: .default) { [weak self] _ in
            guard let self else { return }
            self.pendingImportFormat = format
            let picker = UIDocumentPickerViewController(
                forOpeningContentTypes: [UTType.plainText, UTType.json, UTType.data],
                asCopy: true
            )
            picker.delegate = self
            self.present(picker, animated: true)
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first, let text = try? String(contentsOf: url, encoding: .utf8) else {
            presentMessage("无法读取所选文件")
            return
        }
        handleImportedText(text, format: pendingImportFormat)
    }

    private func handleImportedText(_ text: String, format: PhraseImportFormat) {
        let parsed = PhraseImporter.parse(text, format: format)
        guard !parsed.isEmpty else {
            presentMessage("未解析到短语，请检查文本格式")
            return
        }
        let alert = UIAlertController(
            title: "导入 \(parsed.count) 条短语",
            message: "选择与现有短语的合并方式。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "追加", style: .default) { [weak self] _ in
            guard let self else { return }
            var phrases = self.configuration.phrases
            phrases.append(contentsOf: parsed)
            self.savePhrases(phrases)
        })
        alert.addAction(UIAlertAction(title: "替换现有短语", style: .destructive) { [weak self] _ in
            self?.savePhrases(parsed)
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    private func presentChild(_ editor: PhraseEditorViewController, onUpdated: @escaping (InputConfiguration) -> Void) {
        editor.onConfigurationChanged = { [weak self] updated in
            guard let self else { return }
            self.configuration = updated
            self.onConfigurationChanged?(updated)
            onUpdated(updated)
        }
        present(UINavigationController(rootViewController: editor), animated: true)
    }

    private func savePhrases(_ phrases: [Phrase]) {
        var updated = configuration
        updated.phrases = phrases
        Task { [weak self] in
            guard let self else { return }
            do {
                let saved = try await self.manager.save(updated)
                ConfigDidChangeNotification.postCrossProcess()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.configuration = saved
                    self.onConfigurationChanged?(saved)
                    self.tableView.reloadData()
                }
            } catch {
                self.presentMessage("保存失败：\(error.localizedDescription)")
            }
        }
    }

    private func presentMessage(_ message: String) {
        let alert = UIAlertController(title: "灵犀", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        present(alert, animated: true)
    }
}

private final class PhraseEditorViewController: FormViewController {
    private var phrase: Phrase
    private let isNew: Bool

    init(
        title: String,
        manager: ConfigManager,
        configuration: InputConfiguration,
        phrase: Phrase,
        isNew: Bool
    ) {
        self.phrase = phrase
        self.isNew = isNew
        super.init(title: title, manager: manager, configuration: configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    override func reloadFromConfiguration() { rebuild() }

    private func rebuild() {
        let modes = ["immediate", "afterDelimiter"]
        setSections([
            FormSection(title: "内容", rows: [
                .text(title: "缩写", placeholder: "例如 yx1", value: phrase.keyword) { [weak self] in self?.phrase.keyword = $0 },
                .text(title: "展开内容", placeholder: "展开后的文本", value: phrase.expansion) { [weak self] in self?.phrase.expansion = $0 },
                .text(title: "分组", placeholder: "默认", value: phrase.group) { [weak self] in self?.phrase.group = $0 },
                .toggle(
                    title: "启用",
                    detail: nil,
                    value: phrase.isEnabled,
                    onChange: { [weak self] in self?.phrase.isEnabled = $0 }
                ),
                .toggle(
                    title: "正则匹配",
                    detail: nil,
                    value: phrase.isRegex,
                    onChange: { [weak self] in self?.phrase.isRegex = $0 }
                ),
                .picker(
                    title: "展开时机",
                    detail: nil,
                    options: modes,
                    selected: phrase.expansionMode == .immediate ? 0 : 1,
                    onChange: { [weak self] index in
                        self?.phrase.expansionMode = index == 0 ? .immediate : .afterDelimiter
                        self?.rebuild()
                    }
                )
            ]),
            FormSection(rows: [
                .action(title: "保存", detail: nil, destructive: false, handler: { [weak self] in self?.save() }),
                .action(title: "保存并重载配置", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: true) })
            ] + (isNew ? [] : [
                .action(title: "删除短语", detail: nil, destructive: true, handler: { [weak self] in self?.delete() })
            ]))
        ])
    }

    private func save(reload: Bool = false) {
        var updated = configuration
        if isNew {
            updated.phrases.append(phrase)
        } else {
            updated.phrases = updated.phrases.map { $0.id == phrase.id ? phrase : $0 }
        }
        persist(updated, success: reload ? "已保存并重载配置" : "短语已保存", reload: reload)
    }

    private func delete() {
        var updated = configuration
        updated.phrases.removeAll { $0.id == phrase.id }
        persist(updated, success: "短语已删除", reload: false)
    }
}

// MARK: - 场景配置

private final class SceneProfileListViewController: UITableViewController, ConfigurationConsumer {
    let manager: ConfigManager
    var configuration: InputConfiguration
    var onConfigurationChanged: ((InputConfiguration) -> Void)?

    init(manager: ConfigManager, configuration: InputConfiguration) {
        self.manager = manager
        self.configuration = configuration
        super.init(style: .insetGrouped)
        self.title = "场景配置"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "scene")
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add,
            target: self,
            action: #selector(addScene)
        )
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        configuration.sceneProfiles.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "scene", for: indexPath)
        let scene = configuration.sceneProfiles[indexPath.row]
        cell.textLabel?.text = scene.name.isEmpty ? "(未命名场景)" : scene.name
        let appIDs = scene.appIdentifiers.isEmpty ? "无 App ID" : scene.appIdentifiers.joined(separator: ", ")
        let commands = scene.aiCommands.isEmpty ? "AI 命令不限" : scene.aiCommands.joined(separator: ", ")
        cell.detailTextLabel?.text = "\(appIDs) · \(scene.phraseGroup) · \(commands)"
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let scene = configuration.sceneProfiles[indexPath.row]
        let editor = SceneProfileEditorViewController(
            title: "编辑场景",
            manager: manager,
            configuration: configuration,
            profile: scene,
            isNew: false
        )
        presentChild(editor) { [weak self] in self?.tableView.reloadData() }
    }

    override func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let scene = configuration.sceneProfiles[indexPath.row]
        let action = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            guard let self else { completion(false); return }
            let profiles = self.configuration.sceneProfiles.filter { $0.id != scene.id }
            self.save(profiles, success: "场景已删除")
            completion(true)
        }
        return UISwipeActionsConfiguration(actions: [action])
    }

    @objc private func addScene() {
        let profile = SceneProfile(name: "新场景", phraseGroup: "默认")
        let editor = SceneProfileEditorViewController(
            title: "新增场景",
            manager: manager,
            configuration: configuration,
            profile: profile,
            isNew: true
        )
        presentChild(editor) { [weak self] in self?.tableView.reloadData() }
    }

    private func presentChild(
        _ editor: SceneProfileEditorViewController,
        onUpdated: @escaping () -> Void
    ) {
        editor.onConfigurationChanged = { [weak self] updated in
            guard let self else { return }
            self.configuration = updated
            self.onConfigurationChanged?(updated)
            onUpdated()
        }
        present(UINavigationController(rootViewController: editor), animated: true)
    }

    private func save(_ profiles: [SceneProfile], success: String) {
        let manager = self.manager
        Task { [weak self] in
            guard let self else { return }
            do {
                let saved = try await manager.updateSceneProfiles(profiles)
                ConfigDidChangeNotification.postCrossProcess()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.configuration = saved
                    self.onConfigurationChanged?(saved)
                    self.tableView.reloadData()
                    self.setStatus(success)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.presentMessage("场景保存失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func setStatus(_ message: String) {
        let label = UILabel()
        label.text = message
        label.font = .systemFont(ofSize: 13)
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        tableView.tableFooterView = label
    }

    private func presentMessage(_ message: String) {
        let alert = UIAlertController(title: "灵犀", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好的", style: .default))
        present(alert, animated: true)
    }
}

private final class SceneProfileEditorViewController: FormViewController {
    private let toneOptions: [(title: String, tone: Tone)] = [
        ("简洁", .concise), ("正式", .formal), ("轻松", .relaxed),
        ("共情", .empathetic), ("详细", .detailed)
    ]

    private var profile: SceneProfile
    private let isNew: Bool

    init(
        title: String,
        manager: ConfigManager,
        configuration: InputConfiguration,
        profile: SceneProfile,
        isNew: Bool
    ) {
        self.profile = profile
        self.isNew = isNew
        super.init(title: title, manager: manager, configuration: configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    override func reloadFromConfiguration() { rebuild() }

    private func rebuild() {
        setSections([
            FormSection(title: "场景", footer: "App ID 支持逗号分隔与前缀 * 通配，按列表顺序匹配。", rows: [
                .text(title: "名称", placeholder: "例如 编程", value: profile.name) { [weak self] in self?.profile.name = $0 },
                .text(
                    title: "App ID 规则",
                    placeholder: "com.apple.Mail, com.jetbrains.*",
                    value: profile.appIdentifiers.joined(separator: ", ")
                ) { [weak self] in self?.profile.appIdentifiers = Self.splitList($0) }
            ]),
            FormSection(title: "行为", footer: "短语组留空回退默认组；AI 命令留空不限制。", rows: [
                .text(
                    title: "短语组",
                    placeholder: "默认",
                    value: profile.phraseGroup
                ) { [weak self] in self?.profile.phraseGroup = $0 },
                .picker(
                    title: "语气",
                    detail: nil,
                    options: toneOptions.map(\.title),
                    selected: toneOptions.firstIndex { $0.tone == profile.tone } ?? 0,
                    onChange: { [weak self] index in
                        guard let self, self.toneOptions.indices.contains(index) else { return }
                        self.profile.tone = self.toneOptions[index].tone
                        self.rebuild()
                    }
                ),
                .text(
                    title: "AI 命令",
                    placeholder: "/写, /总结",
                    value: profile.aiCommands.joined(separator: ", ")
                ) { [weak self] in self?.profile.aiCommands = Self.splitList($0) }
            ]),
            FormSection(rows: [
                .action(title: "保存", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: false) }),
                .action(title: "保存并重载配置", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: true) })
            ] + (isNew ? [] : [
                .action(title: "删除场景", detail: nil, destructive: true, handler: { [weak self] in self?.delete() })
            ]))
        ])
    }

    private static func splitList(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func save(reload: Bool) {
        var profiles = configuration.sceneProfiles
        if isNew {
            profiles.append(profile)
        } else {
            profiles = profiles.map { $0.id == profile.id ? profile : $0 }
        }
        let manager = self.manager
        run({
            _ = try await manager.updateSceneProfiles(profiles)
            if reload { _ = try? await manager.load(forceRefresh: true) }
        }, success: reload ? "已保存并重载配置" : "场景已保存")
    }

    private func delete() {
        let profiles = configuration.sceneProfiles.filter { $0.id != profile.id }
        let manager = self.manager
        run({
            _ = try await manager.updateSceneProfiles(profiles)
        }, success: "场景已删除")
    }
}

// MARK: - 脚本管理

private final class ScriptListViewController: UITableViewController, ConfigurationConsumer {
    let manager: ConfigManager
    var configuration: InputConfiguration
    var onConfigurationChanged: ((InputConfiguration) -> Void)?

    init(manager: ConfigManager, configuration: InputConfiguration) {
        self.manager = manager
        self.configuration = configuration
        super.init(style: .insetGrouped)
        self.title = "脚本管理"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "script")
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add,
            target: self,
            action: #selector(addScript)
        )
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        configuration.scripts.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "script", for: indexPath)
        let script = configuration.scripts[indexPath.row]
        cell.textLabel?.text = script.isEnabled ? script.name : "\(script.name)（已停用）"
        cell.detailTextLabel?.text = "\(script.trigger) · \(script.steps.count) 步"
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let script = configuration.scripts[indexPath.row]
        let editor = ScriptEditorViewController(
            title: "编辑脚本",
            manager: manager,
            configuration: configuration,
            script: script,
            isNew: false
        )
        presentChild(editor) { [weak self] in
            self?.tableView.reloadData()
        }
    }

    override func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let script = configuration.scripts[indexPath.row]
        let action = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            guard let self else { completion(false); return }
            var scripts = self.configuration.scripts
            scripts.removeAll { $0.id == script.id }
            self.run({ [weak self] in
                guard let self else { return }
                _ = try await self.manager.updateScripts(scripts)
            }, success: "脚本已删除") {
                self.tableView.reloadData()
            }
            completion(true)
        }
        return UISwipeActionsConfiguration(actions: [action])
    }

    @objc private func addScript() {
        let script = InputScript(name: "新脚本", trigger: "/new", steps: [])
        let editor = ScriptEditorViewController(
            title: "新增脚本",
            manager: manager,
            configuration: configuration,
            script: script,
            isNew: true
        )
        presentChild(editor) { [weak self] in
            self?.tableView.reloadData()
        }
    }

    /// ScriptList 不是 FormViewController，这里提供等价的子页面回写逻辑。
    private func presentChild(_ editor: ScriptEditorViewController, onUpdated: @escaping () -> Void) {
        editor.onConfigurationChanged = { [weak self] updated in
            guard let self else { return }
            self.configuration = updated
            self.onConfigurationChanged?(updated)
            onUpdated()
        }
        present(UINavigationController(rootViewController: editor), animated: true)
    }

    private func run(
        _ operation: @escaping () async throws -> Void,
        success: String,
        completion: @escaping () -> Void
    ) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await operation()
                let updated = await self.manager.current()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.configuration = updated
                    self.onConfigurationChanged?(updated)
                    self.tableView.reloadData()
                    completion()
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    let alert = UIAlertController(title: "灵犀", message: "\(success)失败：\(error.localizedDescription)", preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "好的", style: .default))
                    self.present(alert, animated: true)
                }
            }
        }
    }
}

private final class ScriptEditorViewController: FormViewController {
    private enum StepKind: String, CaseIterable {
        case ai
        case insert
        case delay
        case nextField
        case copy
        case clearContext

        var title: String {
            switch self {
            case .ai: return "AI 指令"
            case .insert: return "插入文本"
            case .delay: return "延时"
            case .nextField: return "下一输入框"
            case .copy: return "复制"
            case .clearContext: return "清除上下文"
            }
        }
    }

    private var script: InputScript
    private let isNew: Bool

    init(
        title: String,
        manager: ConfigManager,
        configuration: InputConfiguration,
        script: InputScript,
        isNew: Bool
    ) {
        self.script = script
        self.isNew = isNew
        super.init(title: title, manager: manager, configuration: configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    override func reloadFromConfiguration() { rebuild() }

    private func kind(of step: ScriptStep) -> StepKind {
        switch step {
        case .ai: return .ai
        case .insert: return .insert
        case .delay: return .delay
        case .nextField: return .nextField
        case .copy: return .copy
        case .clearContext: return .clearContext
        }
    }

    private func defaultStep(for kind: StepKind) -> ScriptStep {
        switch kind {
        case .ai: return .ai(command: "/写")
        case .insert: return .insert(text: "")
        case .delay: return .delay(milliseconds: 200)
        case .nextField: return .nextField
        case .copy: return .copy
        case .clearContext: return .clearContext
        }
    }

    private func rebuild() {
        let allKinds = StepKind.allCases
        var stepRows: [FormRow] = []
        for index in script.steps.indices {
            let step = script.steps[index]
            let currentKind = kind(of: step)
            stepRows.append(.picker(
                title: "步骤 \(index + 1)",
                detail: nil,
                options: allKinds.map { $0.title },
                selected: allKinds.firstIndex(of: currentKind) ?? 0,
                onChange: { [weak self] optionIndex in
                    guard let self, allKinds.indices.contains(optionIndex) else { return }
                    self.script.steps[index] = self.defaultStep(for: allKinds[optionIndex])
                    self.rebuild()
                }
            ))
            switch step {
            case .ai(let command):
                stepRows.append(.text(title: "指令", placeholder: "/写", value: command) { [weak self] in
                    self?.script.steps[index] = .ai(command: $0)
                })
            case .insert(let text):
                stepRows.append(.text(title: "文本", placeholder: "要插入的内容", value: text) { [weak self] in
                    self?.script.steps[index] = .insert(text: $0)
                })
            case .delay(let milliseconds):
                stepRows.append(.text(title: "毫秒", placeholder: "200", value: String(milliseconds)) { [weak self] value in
                    self?.script.steps[index] = .delay(milliseconds: Int(value) ?? 0)
                })
            case .nextField, .copy, .clearContext:
                break
            }
            stepRows.append(.action(
                title: "删除步骤 \(index + 1)",
                detail: nil,
                destructive: true,
                handler: { [weak self] in
                    guard let self else { return }
                    self.script.steps.remove(at: index)
                    self.rebuild()
                }
            ))
        }
        stepRows.append(.action(
            title: "添加步骤",
            detail: nil,
            destructive: false,
            handler: { [weak self] in self?.showStepKinds() }
        ))

        setSections([
            FormSection(title: "脚本", rows: [
                .text(title: "名称", placeholder: "脚本名称", value: script.name) { [weak self] in self?.script.name = $0 },
                .text(title: "触发词", placeholder: "/run", value: script.trigger) { [weak self] in self?.script.trigger = $0 },
                .toggle(title: "启用", detail: nil, value: script.isEnabled) { [weak self] in self?.script.isEnabled = $0 }
            ]),
            FormSection(title: "步骤", footer: "支持 AI、插入文本、延时、下一输入框、复制与清除上下文。", rows: stepRows),
            FormSection(rows: [
                .action(title: "保存脚本", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: false) }),
                .action(title: "保存并重载配置", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: true) })
            ] + (isNew ? [] : [
                .action(title: "删除脚本", detail: nil, destructive: true, handler: { [weak self] in self?.delete() })
            ]))
        ])
    }

    private func showStepKinds() {
        let sheet = UIAlertController(title: "添加步骤", message: nil, preferredStyle: .actionSheet)
        for kind in StepKind.allCases {
            sheet.addAction(UIAlertAction(title: kind.title, style: .default) { [weak self] _ in
                guard let self else { return }
                self.script.steps.append(self.defaultStep(for: kind))
                self.rebuild()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        sheet.popoverPresentationController?.sourceView = view
        present(sheet, animated: true)
    }

    private func save(reload: Bool) {
        var scripts = configuration.scripts
        if isNew {
            scripts.append(script)
        } else {
            scripts = scripts.map { $0.id == script.id ? script : $0 }
        }
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.updateScripts(scripts)
            if reload { _ = try? await self.manager.load(forceRefresh: true) }
        }, success: reload ? "已保存并重载配置" : "脚本已保存")
    }

    private func delete() {
        let scripts = configuration.scripts.filter { $0.id != script.id }
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.updateScripts(scripts)
        }, success: "脚本已删除")
    }
}

// MARK: - 词库设置

private final class DictionarySettingsViewController: FormViewController {
    private let userDictionaryStore: UserDictionaryStore
    private var cloud: CloudDictionaryConfiguration
    private var userDictionary: UserDictionaryConfiguration

    init(
        title: String,
        manager: ConfigManager,
        configuration: InputConfiguration,
        userDictionaryStore: UserDictionaryStore
    ) {
        self.userDictionaryStore = userDictionaryStore
        self.cloud = configuration.cloudDictionary
        self.userDictionary = configuration.userDictionary
        super.init(title: title, manager: manager, configuration: configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    override func reloadFromConfiguration() {
        cloud = configuration.cloudDictionary
        userDictionary = configuration.userDictionary
        rebuild()
    }

    private func rebuild() {
        setSections([
            FormSection(title: "云词库", footer: "需要键盘开启“允许完全访问”后才会发起网络请求。", rows: [
                .toggle(title: "启用云词库", detail: nil, value: cloud.enabled) { [weak self] in self?.cloud.enabled = $0 },
                .text(
                    title: "服务端点",
                    placeholder: "https://example.com/candidates",
                    value: cloud.endpointURL ?? "",
                    onChange: { [weak self] in self?.cloud.endpointURL = $0 }
                )
            ]),
            FormSection(title: "本地词库", rows: [
                .toggle(title: "学习新词", detail: nil, value: userDictionary.learningEnabled) { [weak self] in self?.userDictionary.learningEnabled = $0 },
                .toggle(title: "个人词频", detail: nil, value: userDictionary.personalFrequencyEnabled) { [weak self] in self?.userDictionary.personalFrequencyEnabled = $0 },
                .toggle(title: "云同步", detail: nil, value: userDictionary.cloudSyncEnabled) { [weak self] in self?.userDictionary.cloudSyncEnabled = $0 },
                .action(title: "清除本地已学习词", detail: nil, destructive: true, handler: { [weak self] in self?.confirmClear() })
            ]),
            FormSection(rows: [
                .action(title: "保存", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: false) }),
                .action(title: "保存并重载配置", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: true) })
            ])
        ])
    }

    private func save(reload: Bool) {
        var cloudValue = cloud
        let endpointText = cloudValue.endpointURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        cloudValue.endpointURL = endpointText.isEmpty ? nil : endpointText
        let userValue = userDictionary
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.updateCloudDictionary(cloudValue)
            _ = try await self.manager.updateUserDictionary(userValue)
            if reload { _ = try? await self.manager.load(forceRefresh: true) }
        }, success: reload ? "已保存并重载配置" : "词库设置已保存")
    }

    private func confirmClear() {
        let alert = UIAlertController(
            title: "清除本地已学习词",
            message: "该操作会删除本机学习到的选词记录，无法撤销。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "清除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.run({ [weak self] in
                guard let self else { return }
                await self.userDictionaryStore.clear()
            }, success: "本地已学习词已清除")
        })
        present(alert, animated: true)
    }
}

// MARK: - 手势设置

private final class GestureSettingsViewController: FormViewController {
    private var gesture: GestureConfiguration

    override init(title: String, manager: ConfigManager, configuration: InputConfiguration) {
        self.gesture = configuration.gesture
        super.init(title: title, manager: manager, configuration: configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    override func reloadFromConfiguration() {
        gesture = configuration.gesture
        rebuild()
    }

    private func rebuild() {
        setSections([
            FormSection(title: "手势", rows: [
                .toggle(title: "动态热区", detail: nil, value: gesture.dynamicHotzoneEnabled) { [weak self] in self?.gesture.dynamicHotzoneEnabled = $0 },
                .toggle(title: "滑行删除", detail: nil, value: gesture.swipeDeleteEnabled) { [weak self] in self?.gesture.swipeDeleteEnabled = $0 },
                .toggle(title: "触感反馈", detail: nil, value: gesture.hapticsEnabled) { [weak self] in self?.gesture.hapticsEnabled = $0 },
                .toggle(title: "按键气泡", detail: nil, value: gesture.keyPopupEnabled) { [weak self] in self?.gesture.keyPopupEnabled = $0 },
                .toggle(title: "QuickPath 滑行输入", detail: nil, value: gesture.quickPathEnabled) { [weak self] in self?.gesture.quickPathEnabled = $0 },
                .slider(
                    title: "长按阈值",
                    value: gesture.longPressThreshold,
                    minimum: 0.2,
                    maximum: 1.5,
                    step: 0.05,
                    formatter: { String(format: "%.2f 秒", $0) },
                    onChange: { [weak self] in self?.gesture.longPressThreshold = $0 }
                )
            ]),
            FormSection(rows: [
                .action(title: "保存", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: false) }),
                .action(title: "保存并重载配置", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: true) })
            ])
        ])
    }

    private func save(reload: Bool) {
        let value = gesture
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.updateGesture(
                longPressThreshold: value.longPressThreshold,
                dynamicHotzoneEnabled: value.dynamicHotzoneEnabled,
                swipeDeleteEnabled: value.swipeDeleteEnabled,
                hapticsEnabled: value.hapticsEnabled,
                keyPopupEnabled: value.keyPopupEnabled,
                quickPathEnabled: value.quickPathEnabled
            )
            if reload { _ = try? await self.manager.load(forceRefresh: true) }
        }, success: reload ? "已保存并重载配置" : "手势设置已保存")
    }
}

// MARK: - AI 设置

private final class AISettingsViewController: FormViewController {
    private let toneOptions: [(title: String, tone: Tone)] = [
        ("简洁", .concise),
        ("正式", .formal),
        ("轻松", .relaxed),
        ("共情", .empathetic),
        ("详细", .detailed)
    ]

    private var activeProviderID: String?
    private var providers: [AIProvider]
    private var researchEndpointURL: String?
    private var localFallbackEnabled: Bool
    private var tone: Tone
    private var redactBeforeSend: Bool
    private var sessionContextEnabled: Bool
    private let sessionContextStore: SessionContextStore

    init(
        title: String,
        manager: ConfigManager,
        configuration: InputConfiguration,
        sessionContextStore: SessionContextStore
    ) {
        self.sessionContextStore = sessionContextStore
        self.activeProviderID = configuration.ai.activeProviderID
        self.providers = configuration.ai.providers
        self.researchEndpointURL = configuration.ai.researchEndpointURL
        self.localFallbackEnabled = configuration.ai.localFallbackEnabled
        self.tone = configuration.ai.tone
        self.redactBeforeSend = configuration.privacy.redactBeforeSend
        self.sessionContextEnabled = configuration.privacy.sessionContextEnabled
        super.init(title: title, manager: manager, configuration: configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    override func reloadFromConfiguration() {
        activeProviderID = configuration.ai.activeProviderID
        providers = configuration.ai.providers
        researchEndpointURL = configuration.ai.researchEndpointURL
        localFallbackEnabled = configuration.ai.localFallbackEnabled
        tone = configuration.ai.tone
        redactBeforeSend = configuration.privacy.redactBeforeSend
        sessionContextEnabled = configuration.privacy.sessionContextEnabled
        rebuild()
    }

    private func rebuild() {
        var providerRows: [FormRow] = []
        for provider in providers {
            providerRows.append(.detail(
                title: provider.name.isEmpty ? "(未命名提供方)" : provider.name,
                detail: provider.model,
                handler: { [weak self] in
                    guard let self else { return }
                    let editor = ProviderEditorViewController(
                        title: "编辑提供方",
                        manager: self.manager,
                        configuration: self.configuration,
                        provider: provider
                    )
                    self.presentChild(editor) { [weak self] _ in
                        self?.reloadFromConfiguration()
                    }
                }
            ))
        }
        providerRows.append(.action(
            title: "添加提供方",
            detail: nil,
            destructive: false,
            handler: { [weak self] in
                guard let self else { return }
                let editor = ProviderEditorViewController(
                    title: "新增提供方",
                    manager: self.manager,
                    configuration: self.configuration,
                    provider: nil
                )
                self.presentChild(editor) { [weak self] _ in
                    self?.reloadFromConfiguration()
                }
            }
        ))

        let names = ["legacy（旧版端点）"] + providers.map { $0.name.isEmpty ? $0.id : $0.name }
        let selectedProvider = activeProviderID == nil
            ? 0
            : max(0, (providers.firstIndex { $0.id == activeProviderID } ?? -1) + 1)
        let toneIndex = toneOptions.firstIndex { $0.tone == tone } ?? 0

        setSections([
            FormSection(title: "提供方", footer: "选择 legacy 时使用下方“旧版 API 配置”中的端点与模型。", rows: [
                .picker(
                    title: "当前提供方",
                    detail: nil,
                    options: names,
                    selected: selectedProvider,
                    onChange: { [weak self] index in
                        guard let self else { return }
                        self.activeProviderID = index == 0 ? nil : self.providers[index - 1].id
                        self.rebuild()
                    }
                )
            ] + providerRows),
            FormSection(title: "研究与后备", rows: [
                .text(
                    title: "研究端点 URL",
                    placeholder: "https://example.com/research",
                    value: researchEndpointURL ?? "",
                    onChange: { [weak self] in self?.researchEndpointURL = $0 }
                ),
                .toggle(
                    title: "云端失败时本地后备",
                    detail: nil,
                    value: localFallbackEnabled,
                    onChange: { [weak self] in self?.localFallbackEnabled = $0 }
                ),
                .picker(
                    title: "语气",
                    detail: nil,
                    options: toneOptions.map { $0.title },
                    selected: toneIndex,
                    onChange: { [weak self] index in
                        guard let self, self.toneOptions.indices.contains(index) else { return }
                        self.tone = self.toneOptions[index].tone
                        self.rebuild()
                    }
                )
            ]),
            FormSection(title: "隐私", rows: [
                .toggle(title: "发送前脱敏", detail: nil, value: redactBeforeSend) { [weak self] in self?.redactBeforeSend = $0 },
                .toggle(title: "启用会话上下文", detail: nil, value: sessionContextEnabled) { [weak self] in self?.sessionContextEnabled = $0 },
                .action(title: "清除会话上下文", detail: nil, destructive: false, handler: { [weak self] in self?.clearContext() })
            ]),
            FormSection(rows: [
                .action(title: "保存", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: false) }),
                .action(title: "保存并重载配置", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: true) })
            ])
        ])
    }

    private func save(reload: Bool) {
        let providerID = activeProviderID
        let allProviders = providers
        // updateAIProviders 只在传入非 nil 时覆盖研究端点；传空字符串可显式清空。
        let research = researchEndpointURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let fallback = localFallbackEnabled
        let selectedTone = tone
        let redaction = redactBeforeSend
        let session = sessionContextEnabled
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.updateAIProviders(
                activeProviderID: providerID,
                providers: allProviders,
                researchEndpointURL: research,
                localFallbackEnabled: fallback
            )
            _ = try await self.manager.updateTone(selectedTone)
            _ = try await self.manager.updateRedaction(redactBeforeSend: redaction)
            _ = try await self.manager.updateSessionContext(sessionContextEnabled: session)
            if !session { _ = try await self.manager.clearSessionContext() }
            if reload { _ = try? await self.manager.load(forceRefresh: true) }
        }, success: reload ? "已保存并重载配置" : "AI 设置已保存")
    }

    private func clearContext() {
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.clearSessionContext()
            await self.sessionContextStore.clear()
        }, success: "会话上下文已清除")
    }
}

private final class ProviderEditorViewController: FormViewController {
    private var provider: AIProvider
    private let isNew: Bool

    init(title: String, manager: ConfigManager, configuration: InputConfiguration, provider: AIProvider?) {
        if let provider {
            self.provider = provider
            self.isNew = false
        } else {
            self.provider = AIProvider(name: "新提供方", model: "default")
            self.isNew = true
        }
        super.init(title: title, manager: manager, configuration: configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    override func reloadFromConfiguration() { rebuild() }

    private func rebuild() {
        setSections([
            FormSection(title: "提供方", rows: [
                .value(title: "ID", detail: provider.id),
                .text(title: "名称", placeholder: "OpenAI / 自建服务", value: provider.name) { [weak self] in self?.provider.name = $0 },
                .text(title: "端点 URL", placeholder: "https://api.example.com/v1/chat/completions", value: provider.endpointURL ?? "") { [weak self] in self?.provider.endpointURL = $0 },
                .text(title: "模型", placeholder: "default", value: provider.model) { [weak self] in self?.provider.model = $0 },
                .text(
                    title: "Keychain 账户",
                    placeholder: "INPUT_METHOD_AI_API_KEY",
                    value: provider.apiKeyEnvironmentVariable ?? "",
                    onChange: { [weak self] in self?.provider.apiKeyEnvironmentVariable = $0 }
                )
            ]),
            FormSection(rows: [
                .action(title: "保存", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: false) }),
                .action(title: "保存并重载配置", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: true) })
            ] + (isNew ? [] : [
                .action(title: "删除提供方", detail: nil, destructive: true, handler: { [weak self] in self?.delete() })
            ]))
        ])
    }

    private func save(reload: Bool) {
        var normalized = provider
        let endpointText = normalized.endpointURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        normalized.endpointURL = endpointText.isEmpty ? nil : endpointText
        let accountText = normalized.apiKeyEnvironmentVariable?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        normalized.apiKeyEnvironmentVariable = accountText.isEmpty ? nil : accountText

        var providers = configuration.ai.providers
        if isNew {
            providers.append(normalized)
        } else {
            providers = providers.map { $0.id == normalized.id ? normalized : $0 }
        }
        var activeID = configuration.ai.activeProviderID
        if isNew && activeID == nil { activeID = normalized.id }
        let research = configuration.ai.researchEndpointURL
        let fallback = configuration.ai.localFallbackEnabled
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.updateAIProviders(
                activeProviderID: activeID,
                providers: providers,
                researchEndpointURL: research,
                localFallbackEnabled: fallback
            )
            if reload { _ = try? await self.manager.load(forceRefresh: true) }
        }, success: reload ? "已保存并重载配置" : "提供方已保存")
    }

    private func delete() {
        let providers = configuration.ai.providers.filter { $0.id != provider.id }
        let activeID = configuration.ai.activeProviderID == provider.id ? nil : configuration.ai.activeProviderID
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.updateAIProviders(
                activeProviderID: activeID,
                providers: providers,
                researchEndpointURL: self.configuration.ai.researchEndpointURL,
                localFallbackEnabled: self.configuration.ai.localFallbackEnabled
            )
        }, success: "提供方已删除")
    }
}

// MARK: - 隐私设置

private final class PrivacySettingsViewController: FormViewController {
    private let sessionContextStore: SessionContextStore
    private var privacy: PrivacyConfiguration

    init(
        title: String,
        manager: ConfigManager,
        configuration: InputConfiguration,
        sessionContextStore: SessionContextStore
    ) {
        self.sessionContextStore = sessionContextStore
        self.privacy = configuration.privacy
        super.init(title: title, manager: manager, configuration: configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        rebuild()
    }

    override func reloadFromConfiguration() {
        privacy = configuration.privacy
        rebuild()
    }

    private func rebuild() {
        setSections([
            FormSection(title: "隐私", rows: [
                .toggle(title: "敏感字段模式", detail: nil, value: privacy.privacyModeEnabled) { [weak self] in self?.privacy.privacyModeEnabled = $0 },
                .toggle(title: "剪贴板保护", detail: nil, value: privacy.clipboardProtection) { [weak self] in self?.privacy.clipboardProtection = $0 },
                .toggle(title: "发送前脱敏", detail: nil, value: privacy.redactBeforeSend) { [weak self] in self?.privacy.redactBeforeSend = $0 },
                .toggle(title: "启用会话上下文", detail: nil, value: privacy.sessionContextEnabled) { [weak self] in self?.privacy.sessionContextEnabled = $0 },
                .action(title: "清除会话上下文", detail: nil, destructive: false, handler: { [weak self] in self?.clearContext() })
            ]),
            FormSection(rows: [
                .action(title: "保存", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: false) }),
                .action(title: "保存并重载配置", detail: nil, destructive: false, handler: { [weak self] in self?.save(reload: true) })
            ])
        ])
    }

    private func save(reload: Bool) {
        let privacyValue = privacy
        run({ [weak self] in
            guard let self else { return }
            var updated = self.configuration
            updated.privacy = privacyValue
            _ = try await self.manager.save(updated)
            if !privacyValue.sessionContextEnabled { _ = try await self.manager.clearSessionContext() }
            if reload { _ = try? await self.manager.load(forceRefresh: true) }
        }, success: reload ? "已保存并重载配置" : "隐私设置已保存")
    }

    private func clearContext() {
        run({ [weak self] in
            guard let self else { return }
            _ = try await self.manager.clearSessionContext()
            await self.sessionContextStore.clear()
        }, success: "会话上下文已清除")
    }
}

// MARK: - 旧版 Keychain / API Key 配置

private final class LegacyAISettingsViewController: FormViewController {
    private let endpointField = UITextField()
    private let modelField = UITextField()
    private let apiKeyField = UITextField()
    private let clearKeySwitch = UISwitch()
    private let privacySwitch = UISwitch()
    private let cloudSwitch = UISwitch()
    private let secretStore: any SecretStoring
    private let statusLabel = UILabel()

    init(
        title: String,
        manager: ConfigManager,
        configuration: InputConfiguration,
        secretStore: any SecretStoring
    ) {
        self.secretStore = secretStore
        super.init(title: title, manager: manager, configuration: configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done,
            target: self,
            action: #selector(legacyDone)
        )
        setSections([])
        setupLegacyUI()
        loadLegacyConfiguration()
    }

    @objc private func legacyDone() {
        dismiss(animated: true, completion: nil)
    }

    private func setupLegacyUI() {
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

        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textColor = .secondaryLabel

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        let saveButton = UIButton(type: .system)
        saveButton.setTitle("保存配置", for: .normal)
        saveButton.titleLabel?.font = .boldSystemFont(ofSize: 16)
        saveButton.addTarget(self, action: #selector(saveConfiguration), for: .touchUpInside)

        let reloadButton = UIButton(type: .system)
        reloadButton.setTitle("保存并重载配置", for: .normal)
        reloadButton.titleLabel?.font = .boldSystemFont(ofSize: 15)
        reloadButton.addTarget(self, action: #selector(saveAndReload), for: .touchUpInside)

        stack.addArrangedSubview(legacyLabeledField(title: "Endpoint", field: endpointField))
        stack.addArrangedSubview(legacyLabeledField(title: "模型", field: modelField))
        stack.addArrangedSubview(legacyLabeledField(title: "API Key", field: apiKeyField))
        stack.addArrangedSubview(legacyLabeledSwitch(title: "清除已存密钥", control: clearKeySwitch))
        stack.addArrangedSubview(legacyLabeledSwitch(title: "敏感字段模式", control: privacySwitch))
        stack.addArrangedSubview(legacyLabeledSwitch(title: "云端 AI", control: cloudSwitch))
        stack.addArrangedSubview(saveButton)
        stack.addArrangedSubview(reloadButton)
        stack.addArrangedSubview(statusLabel)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20)
        ])
    }

    private func legacyLabeledField(title: String, field: UITextField) -> UIStackView {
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

    private func legacyLabeledSwitch(title: String, control: UISwitch) -> UIStackView {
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

    private func loadLegacyConfiguration() {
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
        performSave(reload: false)
    }

    @objc private func saveAndReload() {
        performSave(reload: true)
    }

    private func performSave(reload: Bool) {
        let endpointText = endpointField.text ?? ""
        let trimmed = endpointText.trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = trimmed.isEmpty ? nil : trimmed
        let model = modelField.text ?? ""
        let cloudEnabled = cloudSwitch.isOn
        let privacyMode = privacySwitch.isOn
        let typedKey = apiKeyField.text ?? ""
        let shouldClearKey = clearKeySwitch.isOn

        Task { [weak self] in
            guard let self else { return }
            do {
                let configuration = try await self.manager.load()
                let account = Self.keychainAccount(configuration.ai)
                if shouldClearKey {
                    _ = self.secretStore.setSecret(nil, forAccount: account)
                } else if !typedKey.isEmpty {
                    _ = self.secretStore.setSecret(typedKey, forAccount: account)
                }
                _ = try await self.manager.updateAI(
                    endpointURL: endpoint,
                    model: model,
                    apiKeyEnvironmentVariable: configuration.ai.apiKeyEnvironmentVariable ?? "INPUT_METHOD_AI_API_KEY",
                    cloudEnabled: cloudEnabled
                )
                let updated = try await self.manager.updatePrivacy(privacyModeEnabled: privacyMode)
                if reload { _ = try? await self.manager.load(forceRefresh: true) }
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.apiKeyField.text = nil
                    self.clearKeySwitch.isOn = false
                    self.statusLabel.text = (reload ? "已保存并重载 · " : "已保存 · ")
                        + Self.modeDescription(configuration: updated.ai, secrets: self.secretStore)
                    self.configuration = updated
                    self.onConfigurationChanged?(updated)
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
