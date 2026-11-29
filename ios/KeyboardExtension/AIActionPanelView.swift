import UIKit

/// 候选长按的次级 AI 操作、AI 结果交互、地球仪菜单与语气切换复用同一套按钮面板。
public enum KeyboardPanelAction: String, CaseIterable, Sendable {
    case polish
    case translate
    case reply
    case copy
    case regenerate
    case insert
    case replaceSelection
    case tabEdit
    case cancel
    case nextField
    case clearContext
    case oneHanded
    case settings
    case ai
    case privacy
    case paste
    case tone
    case toneConcise
    case toneFormal
    case toneRelaxed
    case toneEmpathetic
    case toneDetailed

    /// 该动作对应的场景 AI 命令；非快捷 AI 动作返回空数组，过滤时始终保留。
    public var sceneAICommands: [String] {
        switch self {
        case .polish: return ["/润色"]
        case .translate: return ["/翻译"]
        case .reply: return ["/回复", "/高情商"]
        default: return []
        }
    }

    /// 会按当前场景允许列表过滤的 AI 快捷动作。
    public static let aiShortcutActions: [KeyboardPanelAction] = [.polish, .translate, .reply]

    /// 按场景允许的 AI 命令过滤快捷动作；允许列表为空时不过滤，非 AI 动作始终保留。
    public static func filteredForScene(
        _ actions: [KeyboardPanelAction],
        allowedAICommands: [String]
    ) -> [KeyboardPanelAction] {
        guard !allowedAICommands.isEmpty else { return actions }
        let allowed = Set(allowedAICommands.map { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.hasPrefix("/") ? trimmed : "/" + trimmed
        })
        return actions.filter { action in
            let commands = action.sceneAICommands
            return commands.isEmpty || commands.contains { allowed.contains($0) }
        }
    }

    public var title: String {
        switch self {
        case .polish: return "润色"
        case .translate: return "翻译"
        case .reply: return "回复"
        case .copy: return "复制"
        case .regenerate: return "重新生成"
        case .insert: return "插入"
        case .replaceSelection: return "替换选中"
        case .tabEdit: return "Tab 编辑态"
        case .cancel: return "Esc 取消"
        case .nextField: return "下一栏"
        case .clearContext: return "清除上下文"
        case .oneHanded: return "单手布局"
        case .settings: return "设置"
        case .ai: return "AI"
        case .privacy: return "隐私"
        case .paste: return "粘贴"
        case .tone: return "语气"
        case .toneConcise: return "简洁"
        case .toneFormal: return "正式"
        case .toneRelaxed: return "轻松"
        case .toneEmpathetic: return "共情"
        case .toneDetailed: return "详细"
        }
    }
}

public protocol AIActionPanelViewDelegate: AnyObject {
    func actionPanel(_ panel: AIActionPanelView, didSelect action: KeyboardPanelAction)
}

/// 浮在键盘上方的圆角操作卡片；按钮按每行 3 个换行排列。
public final class AIActionPanelView: UIView, UIGestureRecognizerDelegate {
    public weak var delegate: AIActionPanelViewDelegate?

    private let titleLabel = UILabel()
    private let resultLabel = UILabel()
    private let stackView = UIStackView()
    private var buttons: [UIButton] = []
    private var currentActions: [KeyboardPanelAction] = []
    private let columns = 3

    public override init(frame: CGRect) {
        super.init(frame: frame)
        buildUI()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        buildUI()
    }

    private func buildUI() {
        backgroundColor = UIColor.systemBackground.withAlphaComponent(0.98)
        layer.cornerRadius = 14
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.24
        layer.shadowRadius = 10
        clipsToBounds = true

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .secondaryLabel
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        resultLabel.font = .systemFont(ofSize: 14)
        resultLabel.textColor = .label
        resultLabel.numberOfLines = 3
        resultLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(resultLabel)

        stackView.axis = .vertical
        stackView.alignment = .fill
        stackView.distribution = .fill
        stackView.spacing = 6
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            titleLabel.heightAnchor.constraint(equalToConstant: 18),

            resultLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            resultLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            resultLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),

            stackView.topAnchor.constraint(equalTo: resultLabel.bottomAnchor, constant: 8),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    /// 配置并呈现面板。enabled 为 false 时按钮呈灰色且不可点（无云端权限/未配置）。
    public func present(
        in container: UIView,
        actions: [KeyboardPanelAction],
        title: String,
        result: String?,
        enabled: Bool
    ) {
        titleLabel.text = title
        resultLabel.text = result
        resultLabel.isHidden = result == nil
        rebuildButtons(with: actions, enabled: enabled)

        if superview !== container {
            container.addSubview(self)
            translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
                trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
                bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
            ])
        }
        isHidden = false
        alpha = 0
        UIView.animate(withDuration: 0.15) { self.alpha = 1 }
    }

    public func dismiss() {
        guard superview != nil else { return }
        isHidden = true
        removeFromSuperview()
    }

    private func rebuildButtons(with actions: [KeyboardPanelAction], enabled: Bool) {
        currentActions = actions
        buttons.forEach { $0.removeFromSuperview() }
        buttons.removeAll()
        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for start in stride(from: 0, to: actions.count, by: columns) {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = 6
            for index in start..<min(start + columns, actions.count) {
                let action = actions[index]
                let button = UIButton(type: .system)
                button.setTitle(action.title, for: .normal)
                button.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
                button.heightAnchor.constraint(equalToConstant: 40).isActive = true
                button.layer.cornerRadius = 8
                button.backgroundColor = UIColor.secondarySystemBackground
                button.isEnabled = enabled
                button.alpha = enabled ? 1 : 0.4
                button.tag = index
                button.addTarget(self, action: #selector(actionTapped(_:)), for: .touchUpInside)
                row.addArrangedSubview(button)
                buttons.append(button)
            }
            stackView.addArrangedSubview(row)
        }
    }

    @objc private func actionTapped(_ button: UIButton) {
        guard currentActions.indices.contains(button.tag) else { return }
        delegate?.actionPanel(self, didSelect: currentActions[button.tag])
    }
}
