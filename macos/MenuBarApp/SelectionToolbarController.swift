import AppKit
import ApplicationServices
import Foundation

/// 选中文本浮层：辅助功能读取选中文本，按钮显式触发 AI 操作。
public final class SelectionToolbarController {
    public static let shared = SelectionToolbarController()

    private let panel: NSPanel
    private let statusLabel = NSTextField(labelWithString: "")
    private var target = MenuTextAccess.capture()

    private init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: 74),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.panel = panel
        panel.contentView = Self.buildContentView(statusLabel: statusLabel, owner: self)
    }

    public func show() {
        target = MenuTextAccess.capture()
        guard let selected = target.snapshot.selectedText, !selected.isEmpty else {
            statusLabel.stringValue = "未读到选中文本：请在系统设置中授予辅助功能权限，或先选中文字"
            positionFallback()
            panel.orderFront(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                self?.panel.orderOut(nil)
            }
            return
        }
        statusLabel.stringValue = "已选中：\(String(selected.prefix(32)))"
        position(near: target.element)
        panel.orderFront(nil)
    }

    public func hide() {
        panel.orderOut(nil)
    }

    private static func buildContentView(statusLabel: NSTextField, owner: SelectionToolbarController?) -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 430, height: 74))
        view.wantsLayer = true
        view.layer?.cornerRadius = 12
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        let buttons = NSStackView()
        buttons.orientation = .horizontal
        buttons.spacing = 6
        buttons.translatesAutoresizingMaskIntoConstraints = false
        for item in [
            ("润色", #selector(SelectionToolbarController.polish)),
            ("翻译", #selector(SelectionToolbarController.translate)),
            ("总结", #selector(SelectionToolbarController.summarize)),
            ("回复", #selector(SelectionToolbarController.reply)),
            ("复制", #selector(SelectionToolbarController.copySelection))
        ] {
            let button = NSButton(title: item.0, target: owner, action: item.1)
            button.bezelStyle = .rounded
            button.font = .systemFont(ofSize: 12)
            buttons.addArrangedSubview(button)
        }
        view.addSubview(buttons)

        NSLayoutConstraint.activate([
            statusLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            buttons.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 6),
            buttons.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            buttons.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10)
        ])
        return view
    }

    private func position(near element: AXUIElement?) {
        guard let element,
              let windowValue = axValue(kAXWindowAttribute as CFString, element: element)
        else {
            positionFallback()
            return
        }
        let window = unsafeBitCast(windowValue, to: AXUIElement.self)
        guard let point = axValue(kAXPositionAttribute as CFString, element: window) as? NSValue,
              let size = axValue(kAXSizeAttribute as CFString, element: window) as? NSValue
        else {
            positionFallback()
            return
        }
        let frame = NSRect(origin: point.pointValue, size: size.sizeValue)
        panel.setFrameOrigin(NSPoint(
            x: frame.midX - panel.frame.width / 2,
            y: min(frame.maxY - 80, (NSScreen.main?.visibleFrame.maxY ?? frame.maxY) - 90)
        ))
    }

    private func positionFallback() {
        guard let frame = NSScreen.main?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.maxY - 120))
    }

    private func axValue(_ name: CFString, element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, name, &value)
        return status == .success ? value : nil
    }

    private func openSidebar(_ command: AICommand) {
        let selected = target.snapshot.selectedText ?? ""
        hide()
        AISidebarController.shared.open(command: command, selectedText: selected)
    }

    @objc private func polish() { openSidebar(.polish(target.snapshot.selectedText ?? "")) }
    @objc private func translate() { openSidebar(.translate(target.snapshot.selectedText ?? "")) }
    @objc private func summarize() { openSidebar(.summarize(target.snapshot.selectedText ?? "")) }
    @objc private func reply() { openSidebar(.reply(target.snapshot.selectedText ?? "", tone: .concise)) }

    @objc private func copySelection() {
        let text = target.snapshot.selectedText ?? ""
        MenuTextAccess.copy(text)
        statusLabel.stringValue = "已复制选中文本"
    }
}
