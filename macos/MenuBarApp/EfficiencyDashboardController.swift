import AppKit
import Foundation

/// macOS 效率看板：本地统计打字速度、AI 节省时间与 TOP 短语。
@MainActor
public final class EfficiencyDashboardController: NSWindowController {
    public static let shared = EfficiencyDashboardController()

    private let store = EfficiencyStatsStore.shared
    private let statusLabel = NSTextField(labelWithString: "")
    private let textView = NSTextView()

    private init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 430),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "效率看板"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        super.init(window: panel)
        panel.contentView = buildContentView()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        Task { await refresh() }
    }

    private func refresh() async {
        let report = await store.snapshot().formattedReport()
        textView.string = report
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        statusLabel.stringValue = "最后更新：\(formatter.string(from: Date())) · 仅本机存储"
    }

    @objc private func refreshTapped() {
        Task { await refresh() }
    }

    @objc private func clearTapped() {
        let alert = NSAlert()
        alert.messageText = "清除效率统计？"
        alert.informativeText = "将删除本机保存的打字速度、AI 节省时间和 TOP 短语统计；不会影响输入内容或个人词库。"
        alert.addButton(withTitle: "清除")
        alert.addButton(withTitle: "取消")
        alert.alertStyle = .warning
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task {
            await store.clear()
            await refresh()
        }
    }

    private func buildContentView() -> NSView {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 480, height: 430))
        root.autoresizingMask = [.width, .height]

        statusLabel.frame = NSRect(x: 16, y: 398, width: 448, height: 18)
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        root.addSubview(statusLabel)

        let scrollView = NSScrollView(frame: NSRect(x: 16, y: 52, width: 448, height: 334))
        scrollView.borderType = .bezelBorder
        scrollView.hasVerticalScroller = true
        scrollView.autoresizingMask = [.width, .height]
        textView.frame = NSRect(x: 0, y: 0, width: 448, height: 334)
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textColor = .labelColor
        textView.backgroundColor = .controlBackgroundColor
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.autoresizingMask = [.width]
        scrollView.documentView = textView
        root.addSubview(scrollView)

        let refreshButton = NSButton(frame: NSRect(x: 16, y: 14, width: 88, height: 26))
        refreshButton.title = "刷新"
        refreshButton.bezelStyle = .rounded
        refreshButton.target = self
        refreshButton.action = #selector(refreshTapped)
        root.addSubview(refreshButton)

        let clearButton = NSButton(frame: NSRect(x: 112, y: 14, width: 104, height: 26))
        clearButton.title = "清除统计"
        clearButton.bezelStyle = .rounded
        clearButton.target = self
        clearButton.action = #selector(clearTapped)
        root.addSubview(clearButton)

        return root
    }
}
