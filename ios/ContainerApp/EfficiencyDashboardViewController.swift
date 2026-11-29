import UIKit

/// iOS 效率看板：读取键盘扩展与容器 App 共享的本地统计。
@MainActor
public final class EfficiencyDashboardViewController: UIViewController {
    private let store: EfficiencyStatsStore
    private let textView = UITextView()
    private let statusLabel = UILabel()

    public init(store: EfficiencyStatsStore = .shared) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
        title = "效率看板"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "清除",
            style: .plain,
            target: self,
            action: #selector(clearTapped)
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "刷新",
            style: .plain,
            target: self,
            action: #selector(refreshTapped)
        )

        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.textColor = .label
        textView.backgroundColor = .systemBackground
        textView.autocorrectionType = .no
        textView.spellCheckingType = .no
        view.addSubview(textView)

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center
        view.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            textView.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -8),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            statusLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12)
        ])

        Task { await refresh() }
    }

    private func refresh() async {
        let report = await store.snapshot().formattedReport()
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        await MainActor.run {
            textView.text = report
            statusLabel.text = "最后更新：\(formatter.string(from: Date())) · 仅本机存储"
        }
    }

    @objc private func refreshTapped() {
        Task { await refresh() }
    }

    @objc private func clearTapped() {
        let alert = UIAlertController(
            title: "清除效率统计？",
            message: "将删除本机保存的打字速度、AI 节省时间和 TOP 短语统计；不会影响输入内容或个人词库。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "清除", style: .destructive) { [weak self] _ in
            Task { await self?.clearStats() }
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    private func clearStats() async {
        await store.clear()
        await refresh()
    }
}
