import AppKit
import Foundation

extension Notification.Name {
    static let macPrivacyStatusCleared = Notification.Name("com.leo12025.inputmethod.privacy.cleared")
}

/// 轻量占位实现：文本为空时直接在文本视图内绘制提示，输入后自动消失。
private final class PlaceholderTextView: NSTextView {
    var placeholder: String = "" {
        didSet { needsDisplay = true }
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholder.isEmpty else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font ?? NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        let inset = textContainerInset
        NSAttributedString(string: placeholder, attributes: attributes)
            .draw(at: NSPoint(x: inset.width, y: inset.height))
    }
}

final class SettingsPanelView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    // 基础 AI / 隐私（保留原有 UI）
    private let endpointField = NSTextField(string: "")
    private let modelField = NSTextField(string: "")
    private let apiKeyField = NSSecureTextField(string: "")
    private let clearKeyCheckbox = NSButton(checkboxWithTitle: "清除已存密钥", target: nil, action: nil)
    private let privacyCheckbox = NSButton(checkboxWithTitle: "敏感字段模式", target: nil, action: nil)
    private let cloudCheckbox = NSButton(checkboxWithTitle: "启用云端 AI", target: nil, action: nil)
    private let statusLabel = NSTextField(labelWithString: "")

    // 短语与变量
    private let phrasePrefixField = NSTextField(string: "")
    private let variableKeyField = NSTextField(string: "")
    private let variableValueField = NSTextField(string: "")
    private let variablesTable = NSTableView()
    private let phraseSearchField = NSTextField(string: "")
    private let phraseKeywordField = NSTextField(string: "")
    private let phraseExpansionField = NSTextField(string: "")
    private let phraseGroupField = NSTextField(string: "")
    private let phraseModePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let phraseRegexCheckbox = NSButton(checkboxWithTitle: "正则匹配", target: nil, action: nil)
    private let phrasesTable = NSTableView()
    private let importFormatPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let importTextView = PlaceholderTextView(frame: .zero)

    // 脚本
    private let scriptNameField = NSTextField(string: "")
    private let scriptTriggerField = NSTextField(string: "")
    private let scriptStepsTextView = PlaceholderTextView(frame: .zero)
    private let scriptsTable = NSTableView()

    // 词典与手势
    private let inputSchemePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let cloudDictCheckbox = NSButton(checkboxWithTitle: "启用云端词典", target: nil, action: nil)
    private let cloudDictEndpointField = NSTextField(string: "")
    private let userLearnCheckbox = NSButton(checkboxWithTitle: "记录用户选词", target: nil, action: nil)
    private let personalFreqCheckbox = NSButton(checkboxWithTitle: "使用个人词频重排", target: nil, action: nil)
    private let userCloudSyncCheckbox = NSButton(checkboxWithTitle: "个人词典云同步", target: nil, action: nil)
    private let dynamicHotzoneCheckbox = NSButton(checkboxWithTitle: "动态屏幕边缘热区", target: nil, action: nil)
    private let hapticsCheckbox = NSButton(checkboxWithTitle: "触感反馈", target: nil, action: nil)
    private let keyPopupCheckbox = NSButton(checkboxWithTitle: "按键气泡", target: nil, action: nil)
    private let quickPathCheckbox = NSButton(checkboxWithTitle: "QuickPath 滑行输入", target: nil, action: nil)

    // AI 高级
    private let providerNameField = NSTextField(string: "")
    private let providerEndpointField = NSTextField(string: "")
    private let providerModelField = NSTextField(string: "")
    private let providerKeyVarField = NSTextField(string: "")
    private let providersTable = NSTableView()
    private let activeProviderPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let researchEndpointField = NSTextField(string: "")
    private let localFallbackCheckbox = NSButton(checkboxWithTitle: "网络失败时使用本地后备", target: nil, action: nil)
    private let tonePopup = NSPopUpButton(frame: .zero, pullsDown: false)

    // 隐私与会话
    private let redactCheckbox = NSButton(checkboxWithTitle: "发送前脱敏身份证/银行卡/手机/邮箱", target: nil, action: nil)
    private let sessionContextCheckbox = NSButton(checkboxWithTitle: "允许会话上下文（姓名/项目）", target: nil, action: nil)

    // 场景配置
    private let scenesTable = NSTableView()
    private let sceneNameField = NSTextField(string: "")
    private let sceneAppIDsField = NSTextField(string: "")
    private let scenePhraseGroupField = NSTextField(string: "")
    private let sceneTonePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let sceneAICommandsField = NSTextField(string: "")

    private let manager: ConfigManager
    private let sessionStore = SessionContextStore()
    private let secretStore = KeychainSecretStore()
    private var configuration = InputConfiguration.default

    private var variableRows: [(key: String, value: String)] = []
    private var phraseRows: [Phrase] = []
    private var displayedPhrases: [Phrase] = []
    private var scriptRows: [InputScript] = []
    private var providerRows: [AIProvider] = []
    private var sceneRows: [SceneProfile] = []

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("InputMethodProduct", isDirectory: true)
        self.manager = ConfigManager(store: FileConfigStore(directory: directory), sessionContextStore: sessionStore)
        super.init(frame: NSRect(x: 0, y: 0, width: 820, height: 680))
        setupUI()
        loadConfiguration()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - UI

    private func setupUI() {
        variablesTable.identifier = NSUserInterfaceItemIdentifier("variables")
        phrasesTable.identifier = NSUserInterfaceItemIdentifier("phrases")
        scriptsTable.identifier = NSUserInterfaceItemIdentifier("scripts")
        providersTable.identifier = NSUserInterfaceItemIdentifier("providers")
        scenesTable.identifier = NSUserInterfaceItemIdentifier("scenes")
        configureColumns(variablesTable, titles: ["变量名", "值"], widths: [240, 480])
        configureColumns(phrasesTable, titles: ["关键词", "展开", "分组", "启用", "模式"],
                         widths: [110, 260, 90, 50, 90])
        configureColumns(scriptsTable, titles: ["名称", "触发", "步骤数"], widths: [180, 140, 80])
        configureColumns(providersTable, titles: ["名称", "端点", "模型", "密钥变量"],
                         widths: [130, 260, 100, 160])
        configureColumns(scenesTable, titles: ["名称", "App ID 规则", "短语组", "语气", "AI 命令"],
                         widths: [100, 240, 90, 70, 180])

        let tabView = NSTabView(frame: NSRect(x: 0, y: 0, width: 800, height: 620))
        tabView.addTabViewItem(tabItem(title: "基础", view: basicTab()))
        tabView.addTabViewItem(tabItem(title: "短语与变量", view: phraseTab()))
        tabView.addTabViewItem(tabItem(title: "脚本", view: scriptTab()))
        tabView.addTabViewItem(tabItem(title: "词典与手势", view: dictionaryTab()))
        tabView.addTabViewItem(tabItem(title: "AI 高级", view: advancedAITab()))
        tabView.addTabViewItem(tabItem(title: "隐私与会话", view: privacyTab()))
        tabView.addTabViewItem(tabItem(title: "场景配置", view: sceneTab()))

        let scroll = NSScrollView(frame: bounds)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = tabView
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)

        tabView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            tabView.topAnchor.constraint(equalTo: scroll.topAnchor),
            tabView.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            tabView.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            tabView.heightAnchor.constraint(equalToConstant: 620)
        ])
    }

    private func tabItem(title: String, view: NSView) -> NSTabViewItem {
        let item = NSTabViewItem(identifier: title)
        item.label = title
        item.view = view
        return item
    }

    private func basicTab() -> NSView {
        endpointField.placeholderString = "https://api.example.com/v1/chat/completions"
        modelField.placeholderString = "模型名称"
        apiKeyField.placeholderString = "API Key（留空并保存可清除）"
        for field in [endpointField, modelField, apiKeyField] { field.font = .systemFont(ofSize: 13) }

        let stack = verticalStack()
        stack.addArrangedSubview(sectionTitle("云端 AI"))
        stack.addArrangedSubview(row(title: "AI Endpoint", field: endpointField))
        stack.addArrangedSubview(row(title: "模型", field: modelField))
        stack.addArrangedSubview(row(title: "API Key", field: apiKeyField))
        stack.addArrangedSubview(clearKeyCheckbox)
        stack.addArrangedSubview(cloudCheckbox)
        stack.addArrangedSubview(privacyCheckbox)
        let saveButton = NSButton(title: "保存配置", target: self, action: #selector(saveConfiguration))
        saveButton.bezelStyle = .rounded
        stack.addArrangedSubview(saveButton)
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        stack.addArrangedSubview(statusLabel)
        return wrapped(stack)
    }

    private func phraseTab() -> NSView {
        phrasePrefixField.placeholderString = "短语前缀，例如 /（留空时保持旧行为）"
        variableKeyField.placeholderString = "变量名"
        variableValueField.placeholderString = "变量值"
        phraseSearchField.placeholderString = "搜索分组 / 关键词 / 展开"
        phraseSearchField.target = self
        phraseSearchField.action = #selector(refreshPhraseSearch)
        phraseKeywordField.placeholderString = "关键词"
        phraseExpansionField.placeholderString = "展开文本，支持 {cursor} / ${cursor}"
        phraseGroupField.placeholderString = "分组"
        phraseModePopup.addItems(withTitles: ["立即展开", "分隔符后展开"])
        importFormatPopup.addItems(withTitles: ["搜狗", "Rime", "Espanso", "Raycast"])
        configureTextView(importTextView, placeholder: "粘贴或选择导入文件内容")

        let stack = verticalStack()
        stack.addArrangedSubview(sectionTitle("触发前缀与变量"))
        stack.addArrangedSubview(row(title: "短语前缀", field: phrasePrefixField))
        stack.addArrangedSubview(tableContainer(variablesTable, height: 100))
        let variableRow = NSStackView()
        variableRow.orientation = .horizontal
        variableRow.spacing = 6
        variableRow.addArrangedSubview(variableKeyField)
        variableRow.addArrangedSubview(variableValueField)
        variableRow.addArrangedSubview(button("添加变量", #selector(addVariable)))
        variableRow.addArrangedSubview(button("删除变量", #selector(deleteVariable)))
        stack.addArrangedSubview(variableRow)

        stack.addArrangedSubview(sectionTitle("短语条目"))
        stack.addArrangedSubview(phraseSearchField)
        stack.addArrangedSubview(tableContainer(phrasesTable, height: 140))
        let phraseFields = NSStackView()
        phraseFields.orientation = .horizontal
        phraseFields.spacing = 6
        phraseFields.addArrangedSubview(phraseKeywordField)
        phraseFields.addArrangedSubview(phraseExpansionField)
        phraseFields.addArrangedSubview(phraseGroupField)
        stack.addArrangedSubview(phraseFields)
        let phraseActions = NSStackView()
        phraseActions.orientation = .horizontal
        phraseActions.spacing = 6
        phraseActions.addArrangedSubview(phraseModePopup)
        phraseActions.addArrangedSubview(phraseRegexCheckbox)
        phraseActions.addArrangedSubview(button("添加短语", #selector(addPhrase)))
        phraseActions.addArrangedSubview(button("删除短语", #selector(deletePhrase)))
        stack.addArrangedSubview(phraseActions)

        stack.addArrangedSubview(sectionTitle("导入四种格式"))
        let formatRow = NSStackView()
        formatRow.orientation = .horizontal
        formatRow.spacing = 6
        formatRow.addArrangedSubview(importFormatPopup)
        formatRow.addArrangedSubview(button("选择文件…", #selector(chooseImportFile)))
        formatRow.addArrangedSubview(button("导入解析", #selector(importPhrases)))
        stack.addArrangedSubview(formatRow)
        stack.addArrangedSubview(textViewContainer(importTextView, height: 100))
        return wrapped(stack)
    }

    private func scriptTab() -> NSView {
        scriptNameField.placeholderString = "脚本名称"
        scriptTriggerField.placeholderString = "触发词，例如 /日报"
        configureTextView(scriptStepsTextView, placeholder: "每行一步：\nai: /润色\ninsert: 文本\ndelay: 200\nnextField\ncopy\nclearContext")

        let stack = verticalStack()
        stack.addArrangedSubview(sectionTitle("脚本"))
        stack.addArrangedSubview(tableContainer(scriptsTable, height: 150))
        let fields = NSStackView()
        fields.orientation = .horizontal
        fields.spacing = 6
        fields.addArrangedSubview(scriptNameField)
        fields.addArrangedSubview(scriptTriggerField)
        stack.addArrangedSubview(fields)
        stack.addArrangedSubview(textViewContainer(scriptStepsTextView, height: 160))
        let actions = NSStackView()
        actions.orientation = .horizontal
        actions.spacing = 6
        actions.addArrangedSubview(button("添加脚本", #selector(addScript)))
        actions.addArrangedSubview(button("保存脚本编辑", #selector(updateScript)))
        actions.addArrangedSubview(button("删除脚本", #selector(deleteScript)))
        stack.addArrangedSubview(actions)
        return wrapped(stack)
    }

    private func dictionaryTab() -> NSView {
        cloudDictEndpointField.placeholderString = "https://example.com/dictionary?pinyin="
        inputSchemePopup.addItems(withTitles: InputScheme.allCases.map(\.title))
        let stack = verticalStack()
        stack.addArrangedSubview(sectionTitle("输入方案"))
        stack.addArrangedSubview(row(title: "方案", field: inputSchemePopup))
        stack.addArrangedSubview(sectionTitle("云端词典"))
        stack.addArrangedSubview(cloudDictCheckbox)
        stack.addArrangedSubview(row(title: "Endpoint", field: cloudDictEndpointField))
        stack.addArrangedSubview(sectionTitle("个人词典"))
        stack.addArrangedSubview(userLearnCheckbox)
        stack.addArrangedSubview(personalFreqCheckbox)
        stack.addArrangedSubview(userCloudSyncCheckbox)
        stack.addArrangedSubview(button("清除个人词典", #selector(clearUserDictionary)))
        stack.addArrangedSubview(sectionTitle("手势与反馈"))
        stack.addArrangedSubview(dynamicHotzoneCheckbox)
        stack.addArrangedSubview(hapticsCheckbox)
        stack.addArrangedSubview(keyPopupCheckbox)
        stack.addArrangedSubview(quickPathCheckbox)
        return wrapped(stack)
    }

    private func advancedAITab() -> NSView {
        providerNameField.placeholderString = "提供方名称"
        providerEndpointField.placeholderString = "https://provider.example/v1"
        providerModelField.placeholderString = "模型"
        providerKeyVarField.placeholderString = "密钥环境变量名"
        researchEndpointField.placeholderString = "查资料独立端点（可选）"
        tonePopup.addItems(withTitles: ["简洁", "正式", "轻松", "共情", "详细"])

        let stack = verticalStack()
        stack.addArrangedSubview(sectionTitle("AI 提供方"))
        stack.addArrangedSubview(tableContainer(providersTable, height: 130))
        let providerFields = NSStackView()
        providerFields.orientation = .horizontal
        providerFields.spacing = 6
        providerFields.addArrangedSubview(providerNameField)
        providerFields.addArrangedSubview(providerEndpointField)
        providerFields.addArrangedSubview(providerModelField)
        providerFields.addArrangedSubview(providerKeyVarField)
        stack.addArrangedSubview(providerFields)
        let providerActions = NSStackView()
        providerActions.orientation = .horizontal
        providerActions.spacing = 6
        providerActions.addArrangedSubview(button("添加提供方", #selector(addProvider)))
        providerActions.addArrangedSubview(button("删除提供方", #selector(deleteProvider)))
        stack.addArrangedSubview(providerActions)
        stack.addArrangedSubview(row(title: "当前使用", field: activeProviderPopup))
        stack.addArrangedSubview(row(title: "研究端点", field: researchEndpointField))
        stack.addArrangedSubview(localFallbackCheckbox)
        stack.addArrangedSubview(row(title: "语气", field: tonePopup))
        return wrapped(stack)
    }

    private func privacyTab() -> NSView {
        let stack = verticalStack()
        stack.addArrangedSubview(sectionTitle("隐私"))
        stack.addArrangedSubview(redactCheckbox)
        stack.addArrangedSubview(sessionContextCheckbox)
        stack.addArrangedSubview(button("清除会话上下文", #selector(clearSessionContext)))
        let note = NSTextField(labelWithString: "隐私拦截时不会调用云端 AI；自动字段检测与手动隐私模式同时生效。")
        note.font = .systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor
        stack.addArrangedSubview(note)
        return wrapped(stack)
    }

    private func sceneTab() -> NSView {
        sceneNameField.placeholderString = "场景名称"
        sceneAppIDsField.placeholderString = "App ID，逗号分隔，支持前缀 * 通配"
        scenePhraseGroupField.placeholderString = "短语组，例如 工作（留空回退默认组）"
        sceneAICommandsField.placeholderString = "AI 命令，逗号分隔，例如 /写,/总结（留空不限制）"
        sceneTonePopup.addItems(withTitles: ["简洁", "正式", "轻松", "共情", "详细"])

        let stack = verticalStack()
        stack.addArrangedSubview(sectionTitle("场景规则"))
        stack.addArrangedSubview(tableContainer(scenesTable, height: 150))
        let fields = NSStackView()
        fields.orientation = .horizontal
        fields.spacing = 6
        fields.addArrangedSubview(sceneNameField)
        fields.addArrangedSubview(sceneAppIDsField)
        stack.addArrangedSubview(fields)
        let detailFields = NSStackView()
        detailFields.orientation = .horizontal
        detailFields.spacing = 6
        detailFields.addArrangedSubview(scenePhraseGroupField)
        detailFields.addArrangedSubview(sceneTonePopup)
        detailFields.addArrangedSubview(sceneAICommandsField)
        stack.addArrangedSubview(detailFields)
        let actions = NSStackView()
        actions.orientation = .horizontal
        actions.spacing = 6
        actions.addArrangedSubview(button("添加场景", #selector(addScene)))
        actions.addArrangedSubview(button("保存场景编辑", #selector(updateScene)))
        actions.addArrangedSubview(button("删除场景", #selector(deleteScene)))
        stack.addArrangedSubview(actions)
        let note = NSTextField(labelWithString: "场景按列表顺序匹配；AI 命令为空表示该场景不限制命令。")
        note.font = .systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor
        stack.addArrangedSubview(note)
        return wrapped(stack)
    }

    private func verticalStack() -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    private func wrapped(_ stack: NSStackView) -> NSView {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 780, height: 580))
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16)
        ])
        return container
    }

    private func sectionTitle(_ title: String) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = .boldSystemFont(ofSize: 13)
        return label
    }

    private func row(title: String, field: NSView) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        row.alignment = .centerY
        let label = NSTextField(labelWithString: title)
        label.alignment = .right
        label.widthAnchor.constraint(equalToConstant: 110).isActive = true
        field.widthAnchor.constraint(equalToConstant: 380).isActive = true
        row.addArrangedSubview(label)
        row.addArrangedSubview(field)
        return row
    }

    private func button(_ title: String, _ action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.font = .systemFont(ofSize: 12)
        return button
    }

    private func configureTextView(_ textView: PlaceholderTextView, placeholder: String) {
        textView.font = .systemFont(ofSize: 12)
        textView.isRichText = false
        textView.textContainerInset = NSSize(width: 4, height: 4)
        textView.placeholder = placeholder
        textView.string = ""
        textView.needsDisplay = true
    }

    private func tableContainer(_ table: NSTableView, height: CGFloat) -> NSView {
        table.rowHeight = 22
        table.usesAlternatingRowBackgroundColors = true
        table.dataSource = self
        table.delegate = self
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: height).isActive = true
        scroll.widthAnchor.constraint(equalToConstant: 740).isActive = true
        return scroll
    }

    private func textViewContainer(_ textView: NSTextView, height: CGFloat) -> NSView {
        let scroll = NSScrollView()
        scroll.documentView = textView
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: height).isActive = true
        scroll.widthAnchor.constraint(equalToConstant: 740).isActive = true
        return scroll
    }

    // MARK: - Load / Save

    private func loadConfiguration() {
        Task { [weak self] in
            guard let self else { return }
            let configuration = try? await self.manager.load(forceRefresh: true)
            let loaded = configuration ?? InputConfiguration.default
            let hasKey = self.secretStore.secret(forAccount: Self.keychainAccount(loaded.ai)) != nil
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.apply(configuration: loaded, hasKey: hasKey)
            }
        }
    }

    private func apply(configuration: InputConfiguration, hasKey: Bool) {
        self.configuration = configuration
        endpointField.stringValue = configuration.ai.endpointURL ?? ""
        modelField.stringValue = configuration.ai.model
        apiKeyField.stringValue = ""
        apiKeyField.placeholderString = hasKey ? "已保存，留空保持不变" : "API Key（留空表示清除）"
        clearKeyCheckbox.state = .off
        cloudCheckbox.state = configuration.ai.cloudEnabled ? .on : .off
        privacyCheckbox.state = configuration.privacy.privacyModeEnabled ? .on : .off

        phrasePrefixField.stringValue = configuration.phrasePrefix
        variableRows = configuration.customVariables
            .map { (key: $0.key, value: $0.value) }
            .sorted { $0.key < $1.key }
        phraseRows = configuration.phrases
        scriptRows = configuration.scripts
        providerRows = configuration.ai.providers
        sceneRows = configuration.sceneProfiles
        refreshPhraseFilter()

        inputSchemePopup.selectItem(at: Self.inputSchemeIndex(configuration.inputScheme))
        cloudDictCheckbox.state = configuration.cloudDictionary.enabled ? .on : .off
        cloudDictEndpointField.stringValue = configuration.cloudDictionary.endpointURL ?? ""
        userLearnCheckbox.state = configuration.userDictionary.learningEnabled ? .on : .off
        personalFreqCheckbox.state = configuration.userDictionary.personalFrequencyEnabled ? .on : .off
        userCloudSyncCheckbox.state = configuration.userDictionary.cloudSyncEnabled ? .on : .off
        dynamicHotzoneCheckbox.state = configuration.gesture.dynamicHotzoneEnabled ? .on : .off
        hapticsCheckbox.state = configuration.gesture.hapticsEnabled ? .on : .off
        keyPopupCheckbox.state = configuration.gesture.keyPopupEnabled ? .on : .off
        quickPathCheckbox.state = configuration.gesture.quickPathEnabled ? .on : .off

        researchEndpointField.stringValue = configuration.ai.researchEndpointURL ?? ""
        localFallbackCheckbox.state = configuration.ai.localFallbackEnabled ? .on : .off
        tonePopup.selectItem(at: Self.toneIndex(configuration.ai.tone))
        refreshProviderPopup(activeID: configuration.ai.activeProviderID)

        redactCheckbox.state = configuration.privacy.redactBeforeSend ? .on : .off
        sessionContextCheckbox.state = configuration.privacy.sessionContextEnabled ? .on : .off

        [variablesTable, phrasesTable, scriptsTable, providersTable, scenesTable].forEach { $0.reloadData() }
        statusLabel.stringValue = "已加载配置 · \(Self.modeDescription(configuration: configuration.ai, secrets: secretStore))"
    }

    @objc private func saveConfiguration() {
        let endpoint = endpointField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyText = apiKeyField.stringValue
        let clearKey = clearKeyCheckbox.state == .on

        Task { [weak self] in
            guard let self else { return }
            do {
                var updated = self.configuration
                updated.phrases = self.phraseRows
                updated.phrasePrefix = self.phrasePrefixField.stringValue
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                var variables: [String: String] = [:]
                for row in self.variableRows where !row.key.isEmpty {
                    variables[row.key] = row.value
                }
                updated.customVariables = variables
                updated.scripts = self.scriptRows
                updated.sceneProfiles = self.sceneRows
                updated.inputScheme = Self.inputScheme(at: self.inputSchemePopup.indexOfSelectedItem)

                updated.cloudDictionary = CloudDictionaryConfiguration(
                    enabled: self.cloudDictCheckbox.state == .on,
                    endpointURL: Self.optional(self.cloudDictEndpointField.stringValue)
                )
                updated.userDictionary = UserDictionaryConfiguration(
                    learningEnabled: self.userLearnCheckbox.state == .on,
                    personalFrequencyEnabled: self.personalFreqCheckbox.state == .on,
                    cloudSyncEnabled: self.userCloudSyncCheckbox.state == .on
                )
                updated.gesture.longPressThreshold = self.configuration.gesture.longPressThreshold
                updated.gesture.dynamicHotzoneEnabled = self.dynamicHotzoneCheckbox.state == .on
                updated.gesture.swipeDeleteEnabled = self.configuration.gesture.swipeDeleteEnabled
                updated.gesture.hapticsEnabled = self.hapticsCheckbox.state == .on
                updated.gesture.keyPopupEnabled = self.keyPopupCheckbox.state == .on
                updated.gesture.quickPathEnabled = self.quickPathCheckbox.state == .on

                updated.ai.endpointURL = endpoint.isEmpty ? nil : endpoint
                updated.ai.model = self.modelField.stringValue
                updated.ai.cloudEnabled = self.cloudCheckbox.state == .on
                updated.ai.providers = self.providerRows
                updated.ai.activeProviderID = self.selectedProviderID()
                updated.ai.researchEndpointURL = Self.optional(self.researchEndpointField.stringValue)
                updated.ai.localFallbackEnabled = self.localFallbackCheckbox.state == .on
                updated.ai.tone = Self.tone(at: self.tonePopup.indexOfSelectedItem)

                updated.privacy.privacyModeEnabled = self.privacyCheckbox.state == .on
                updated.privacy.redactBeforeSend = self.redactCheckbox.state == .on
                let sessionEnabled = self.sessionContextCheckbox.state == .on
                updated.privacy.sessionContextEnabled = sessionEnabled
                if !sessionEnabled { await self.sessionStore.clear() }

                let account = Self.keychainAccount(updated.ai)
                if clearKey {
                    self.secretStore.setSecret(nil, forAccount: account)
                } else if !keyText.isEmpty {
                    self.secretStore.setSecret(keyText, forAccount: account)
                }

                let saved = try await self.manager.save(updated)
                Self.postConfigurationDidChange()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.configuration = saved
                    self.apiKeyField.stringValue = ""
                    self.clearKeyCheckbox.state = .off
                    self.statusLabel.stringValue =
                        "已保存 · \(Self.modeDescription(configuration: saved.ai, secrets: self.secretStore))"
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.statusLabel.stringValue = "保存失败：\(error.localizedDescription)"
                }
            }
        }
    }

    static func keychainAccount(_ ai: AIConfiguration) -> String {
        let name = ai.apiKeyEnvironmentVariable?.trimmingCharacters(in: .whitespacesAndNewlines)
        return name?.isEmpty == false ? name! : "INPUT_METHOD_AI_API_KEY"
    }

    /// 保存成功后广播给菜单宿主、输入法等进程；ConfigManager 本身不主动 post，避免自身写回形成环路。
    private static func postConfigurationDidChange() {
        ConfigDidChangeNotification.post()
        DistributedNotificationCenter.default().postNotificationName(
            ConfigDidChangeNotification.name,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    private static func splitList(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func modeDescription(
        configuration: AIConfiguration,
        secrets: any SecretStoring
    ) -> String {
        AIServiceFactory.isConfigured(configuration: configuration, secrets: secrets)
            ? "真实 AI 已就绪" : "当前为 Mock 模式"
    }

    private static func optional(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func inputScheme(at index: Int) -> InputScheme {
        guard InputScheme.allCases.indices.contains(index) else { return .pinyin }
        return InputScheme.allCases[index]
    }

    private static func inputSchemeIndex(_ scheme: InputScheme) -> Int {
        InputScheme.allCases.firstIndex(of: scheme) ?? 0
    }

    private static let tones: [Tone] = [.concise, .formal, .relaxed, .empathetic, .detailed]

    private static func tone(at index: Int) -> Tone {
        guard tones.indices.contains(index) else { return .concise }
        return tones[index]
    }

    private static func toneIndex(_ tone: Tone) -> Int {
        tones.firstIndex(of: tone) ?? 0
    }

    private func configureColumns(_ table: NSTableView, titles: [String], widths: [CGFloat]) {
        for (index, title) in titles.enumerated() {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("col\(index)"))
            column.title = title
            column.width = index < widths.count ? widths[index] : 100
            table.addTableColumn(column)
        }
    }

    private func status(_ message: String) {
        statusLabel.stringValue = message
    }
}

// MARK: - 表格数据

extension SettingsPanelView {
    func refreshPhraseFilter() {
        let query = phraseSearchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty {
            displayedPhrases = phraseRows
        } else {
            displayedPhrases = phraseRows.filter { phrase in
                phrase.keyword.lowercased().contains(query)
                    || phrase.expansion.lowercased().contains(query)
                    || phrase.group.lowercased().contains(query)
            }
        }
        phrasesTable.reloadData()
    }

    public func numberOfRows(in tableView: NSTableView) -> Int {
        switch tableView.identifier?.rawValue {
        case "variables": return variableRows.count
        case "phrases": return displayedPhrases.count
        case "scripts": return scriptRows.count
        case "providers": return providerRows.count
        case "scenes": return sceneRows.count
        default: return 0
        }
    }

    public func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        guard let column = tableColumn?.identifier.rawValue else { return nil }
        let index = Int(column.dropFirst("col".count)) ?? 0
        switch tableView.identifier?.rawValue {
        case "variables":
            guard variableRows.indices.contains(row) else { return nil }
            return index == 0 ? variableRows[row].key : variableRows[row].value
        case "phrases":
            guard displayedPhrases.indices.contains(row) else { return nil }
            let phrase = displayedPhrases[row]
            switch index {
            case 0: return phrase.keyword
            case 1: return phrase.expansion
            case 2: return phrase.group
            case 3: return phrase.isEnabled ? "是" : "否"
            default: return phrase.expansionMode == .immediate ? "立即" : "分隔符"
            }
        case "scripts":
            guard scriptRows.indices.contains(row) else { return nil }
            let script = scriptRows[row]
            switch index {
            case 0: return script.name
            case 1: return script.trigger
            default: return "\(script.steps.count)"
            }
        case "providers":
            guard providerRows.indices.contains(row) else { return nil }
            let provider = providerRows[row]
            switch index {
            case 0: return provider.name
            case 1: return provider.endpointURL ?? ""
            case 2: return provider.model
            default: return provider.apiKeyEnvironmentVariable ?? ""
            }
        case "scenes":
            guard sceneRows.indices.contains(row) else { return nil }
            let scene = sceneRows[row]
            switch index {
            case 0: return scene.name
            case 1: return scene.appIdentifiers.joined(separator: ", ")
            case 2: return scene.phraseGroup
            case 3: return scene.tone.rawValue
            default: return scene.aiCommands.joined(separator: ", ")
            }
        default:
            return nil
        }
    }

    public func tableViewSelectionDidChange(_ notification: Notification) {
        guard let table = notification.object as? NSTableView else { return }
        let row = table.selectedRow
        if table === scriptsTable, scriptRows.indices.contains(row) {
            let script = scriptRows[row]
            scriptNameField.stringValue = script.name
            scriptTriggerField.stringValue = script.trigger
            scriptStepsTextView.string = Self.decodeSteps(script.steps)
            scriptStepsTextView.needsDisplay = true
        }
        if table === providersTable, providerRows.indices.contains(row) {
            let provider = providerRows[row]
            providerNameField.stringValue = provider.name
            providerEndpointField.stringValue = provider.endpointURL ?? ""
            providerModelField.stringValue = provider.model
            providerKeyVarField.stringValue = provider.apiKeyEnvironmentVariable ?? ""
        }
        if table === variablesTable, variableRows.indices.contains(row) {
            variableKeyField.stringValue = variableRows[row].key
            variableValueField.stringValue = variableRows[row].value
        }
        if table === scenesTable, sceneRows.indices.contains(row) {
            let scene = sceneRows[row]
            sceneNameField.stringValue = scene.name
            sceneAppIDsField.stringValue = scene.appIdentifiers.joined(separator: ", ")
            scenePhraseGroupField.stringValue = scene.phraseGroup
            sceneTonePopup.selectItem(at: Self.toneIndex(scene.tone))
            sceneAICommandsField.stringValue = scene.aiCommands.joined(separator: ", ")
        }
    }
}

// MARK: - 编辑动作

extension SettingsPanelView {
    @objc private func refreshPhraseSearch() { refreshPhraseFilter() }

    @objc private func addVariable() {
        let key = variableKeyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { status("请输入变量名"); return }
        if let index = variableRows.firstIndex(where: { $0.key == key }) {
            variableRows[index].value = variableValueField.stringValue
        } else {
            variableRows.append((key: key, value: variableValueField.stringValue))
        }
        variableRows.sort { $0.key < $1.key }
        variablesTable.reloadData()
        status("变量已更新")
    }

    @objc private func deleteVariable() {
        let row = variablesTable.selectedRow
        guard variableRows.indices.contains(row) else { status("请先选择变量"); return }
        variableRows.remove(at: row)
        variablesTable.reloadData()
        status("变量已删除")
    }

    @objc private func addPhrase() {
        let keyword = phraseKeywordField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { status("请输入短语关键词"); return }
        let phrase = Phrase(
            keyword: keyword,
            expansion: phraseExpansionField.stringValue,
            group: phraseGroupField.stringValue.isEmpty ? "默认" : phraseGroupField.stringValue,
            isEnabled: true,
            expansionMode: phraseModePopup.indexOfSelectedItem == 1 ? .afterDelimiter : .immediate,
            isRegex: phraseRegexCheckbox.state == .on
        )
        phraseRows.append(phrase)
        refreshPhraseFilter()
        status("短语已添加")
    }

    @objc private func deletePhrase() {
        let row = phrasesTable.selectedRow
        guard displayedPhrases.indices.contains(row) else { status("请先选择短语"); return }
        let id = displayedPhrases[row].id
        phraseRows.removeAll { $0.id == id }
        refreshPhraseFilter()
        status("短语已删除")
    }

    @objc private func importPhrases() {
        let format = PhraseImportFormat.allCases[min(max(0, importFormatPopup.indexOfSelectedItem), 3)]
        let imported = PhraseImporter.parse(importTextView.string, format: format)
        guard !imported.isEmpty else { status("未从该格式解析出短语"); return }
        phraseRows.append(contentsOf: imported)
        refreshPhraseFilter()
        status("已导入 \(imported.count) 条短语（保存后生效）")
    }

    @objc private func chooseImportFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedFileTypes = ["txt", "json", "yaml", "yml", "csv"]
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            let text = try? String(contentsOf: url, encoding: .utf8)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.importTextView.string = text ?? ""
                self.importTextView.needsDisplay = true
                self.status("已读取 \(url.lastPathComponent)，请选择格式并导入")
            }
        }
    }

    @objc private func addScript() {
        let name = scriptNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let trigger = scriptTriggerField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !trigger.isEmpty else { status("请输入脚本名称与触发词"); return }
        scriptRows.append(InputScript(
            name: name,
            trigger: trigger,
            steps: Self.encodeSteps(scriptStepsTextView.string)
        ))
        scriptsTable.reloadData()
        status("脚本已添加")
    }

    @objc private func updateScript() {
        let row = scriptsTable.selectedRow
        guard scriptRows.indices.contains(row) else { status("请先选择脚本"); return }
        scriptRows[row].name = scriptNameField.stringValue
        scriptRows[row].trigger = scriptTriggerField.stringValue
        scriptRows[row].steps = Self.encodeSteps(scriptStepsTextView.string)
        scriptsTable.reloadData()
        status("脚本编辑已保存（点击“保存配置”写入磁盘）")
    }

    @objc private func deleteScript() {
        let row = scriptsTable.selectedRow
        guard scriptRows.indices.contains(row) else { status("请先选择脚本"); return }
        scriptRows.remove(at: row)
        scriptsTable.reloadData()
        status("脚本已删除")
    }

    @objc private func addProvider() {
        let name = providerNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { status("请输入提供方名称"); return }
        providerRows.append(AIProvider(
            name: name,
            endpointURL: Self.optional(providerEndpointField.stringValue),
            model: providerModelField.stringValue.isEmpty ? "default" : providerModelField.stringValue,
            apiKeyEnvironmentVariable: Self.optional(providerKeyVarField.stringValue)
        ))
        providersTable.reloadData()
        refreshProviderPopup(activeID: nil)
        status("提供方已添加")
    }

    @objc private func deleteProvider() {
        let row = providersTable.selectedRow
        guard providerRows.indices.contains(row) else { status("请先选择提供方"); return }
        providerRows.remove(at: row)
        providersTable.reloadData()
        refreshProviderPopup(activeID: nil)
        status("提供方已删除")
    }

    private func refreshProviderPopup(activeID: String?) {
        activeProviderPopup.removeAllItems()
        activeProviderPopup.addItem(withTitle: "（传统端点）")
        for provider in providerRows {
            activeProviderPopup.addItem(withTitle: "\(provider.name)（\(String(provider.id.prefix(6)))）")
        }
        if let activeID, let index = providerRows.firstIndex(where: { $0.id == activeID }) {
            activeProviderPopup.selectItem(at: index + 1)
        } else {
            activeProviderPopup.selectItem(at: 0)
        }
    }

    private func selectedProviderID() -> String? {
        let index = activeProviderPopup.indexOfSelectedItem
        guard index > 0, providerRows.indices.contains(index - 1) else { return nil }
        return providerRows[index - 1].id
    }

    @objc private func addScene() {
        let name = sceneNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { status("请输入场景名称"); return }
        let scene = SceneProfile(
            name: name,
            appIdentifiers: Self.splitList(sceneAppIDsField.stringValue),
            phraseGroup: Self.splitList(scenePhraseGroupField.stringValue).first ?? "默认",
            tone: Self.tone(at: sceneTonePopup.indexOfSelectedItem),
            aiCommands: Self.splitList(sceneAICommandsField.stringValue)
        )
        sceneRows.append(scene)
        persistScenes(success: "场景已添加并生效")
    }

    @objc private func updateScene() {
        let row = scenesTable.selectedRow
        guard sceneRows.indices.contains(row) else { status("请先选择场景"); return }
        let name = sceneNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { status("请输入场景名称"); return }
        sceneRows[row] = SceneProfile(
            id: sceneRows[row].id,
            name: name,
            appIdentifiers: Self.splitList(sceneAppIDsField.stringValue),
            phraseGroup: Self.splitList(scenePhraseGroupField.stringValue).first ?? "默认",
            tone: Self.tone(at: sceneTonePopup.indexOfSelectedItem),
            aiCommands: Self.splitList(sceneAICommandsField.stringValue)
        )
        persistScenes(success: "场景编辑已保存并生效")
    }

    @objc private func deleteScene() {
        let row = scenesTable.selectedRow
        guard sceneRows.indices.contains(row) else { status("请先选择场景"); return }
        sceneRows.remove(at: row)
        persistScenes(success: "场景已删除并生效")
    }

    private func persistScenes(success: String) {
        Task { [weak self] in
            guard let self else { return }
            do {
                let saved = try await self.manager.updateSceneProfiles(self.sceneRows)
                Self.postConfigurationDidChange()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.configuration = saved
                    self.sceneRows = saved.sceneProfiles
                    self.scenesTable.reloadData()
                    self.status(success)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.status("场景保存失败：\(error.localizedDescription)")
                }
            }
        }
    }

    @objc private func clearUserDictionary() {
        Task { [weak self] in
            let store = UserDictionaryStore(directory: Self.dictionaryDirectory)
            await store.clear()
            DispatchQueue.main.async { self?.status("个人词典已清除") }
        }
    }

    @objc private func clearSessionContext() {
        Task { [weak self] in
            guard let self else { return }
            _ = try? await self.manager.clearSessionContext()
            await self.sessionStore.clear()
            DistributedNotificationCenter.default().postNotificationName(
                .macPrivacyStatusCleared,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            DispatchQueue.main.async { self.status("会话上下文已清除") }
        }
    }

    private static var dictionaryDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("InputMethodProduct", isDirectory: true)
    }

    private static func encodeSteps(_ text: String) -> [ScriptStep] {
        text.split(whereSeparator: \.isNewline).compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { return nil }
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            let kind = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = parts.count > 1
                ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            switch kind {
            case "ai": return .ai(command: value)
            case "insert": return .insert(text: value)
            case "delay": return .delay(milliseconds: Int(value) ?? 0)
            case "nextfield": return .nextField
            case "copy": return .copy
            case "clearcontext": return .clearContext
            default: return nil
            }
        }
    }

    private static func decodeSteps(_ steps: [ScriptStep]) -> String {
        steps.map { step in
            switch step {
            case .ai(let command): return "ai: \(command)"
            case .insert(let text): return "insert: \(text)"
            case .delay(let milliseconds): return "delay: \(milliseconds)"
            case .nextField: return "nextField"
            case .copy: return "copy"
            case .clearContext: return "clearContext"
            }
        }.joined(separator: "\n")
    }
}
