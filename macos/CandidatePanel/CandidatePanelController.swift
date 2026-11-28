import AppKit
import Foundation

public enum CandidateAIAction: String, Sendable {
    case polish
    case translate
    case reply
    case copy
    case regenerate
}

public protocol CandidatePanelDelegate: AnyObject {
    func candidatePanel(_ panel: CandidatePanelController, didSelect candidate: String, at index: Int)
    func candidatePanel(_ panel: CandidatePanelController, didRequestAI action: CandidateAIAction, for candidate: String)
    func candidatePanelDidRequestMore(_ panel: CandidatePanelController)
    func candidatePanelDidRequestAIPanel(_ panel: CandidatePanelController)
    func candidatePanelDidCancel(_ panel: CandidatePanelController)
    func candidatePanel(_ panel: CandidatePanelController, didHighlight candidate: String)
}

/// 自绘候选面板：不依赖 IMKCandidates 的排版，由输入法控制器直接驱动键盘事件。
public final class CandidatePanelController: NSWindowController {
    public weak var delegate: CandidatePanelDelegate?

    private let panelView: CandidatePanelView
    private var allCandidates: [String] = []
    private var selectedIndex = 0
    private var statusText = ""
    private var isExpanded = false

    private let compactRows = 5
    private let expandedRows = 14
    private let rowHeight: CGFloat = 30
    private let footerHeight: CGFloat = 32
    private let panelWidth: CGFloat = 340

    public init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 120),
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
        panel.acceptsMouseMovedEvents = true

        let view = CandidatePanelView(frame: panel.contentLayoutRect)
        panel.contentView = view
        self.panelView = view

        super.init(window: panel)
        view.controller = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public var currentCandidates: [String] { allCandidates }

    public var selectedCandidate: String? {
        guard allCandidates.indices.contains(selectedIndex) else { return nil }
        return allCandidates[selectedIndex]
    }

    public var visibleCandidates: [String] {
        Array(allCandidates.prefix(isExpanded ? expandedRows : compactRows))
    }

    public func update(_ candidates: [String], status: String? = nil) {
        allCandidates = candidates
        if selectedIndex >= allCandidates.count { selectedIndex = 0 }
        if let status { statusText = status }
        panelView.reload()
        layoutWindow()
    }

    public func setStatus(_ status: String) {
        statusText = status
        panelView.reload()
    }

    public func clearStatus() {
        statusText = ""
        panelView.reload()
    }

    public func show(at caretRect: NSRect? = nil) {
        layoutWindow()
        if let caretRect {
            let screen = NSScreen.screens.first { $0.frame.contains(caretRect.origin) } ?? NSScreen.main
            let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1024, height: 768)
            let origin = CGPoint(
                x: min(max(caretRect.minX, visible.minX), max(visible.maxX - panelWidth, visible.minX)),
                y: min(max(caretRect.minY - (window?.frame.height ?? 0) - 6, visible.minY),
                       max(visible.maxY - (window?.frame.height ?? 0), visible.minY))
            )
            window?.setFrameOrigin(origin)
        } else if let visible = NSScreen.main?.visibleFrame {
            window?.setFrameOrigin(CGPoint(x: visible.midX - panelWidth / 2, y: visible.minY + 80))
        }
        window?.orderFront(nil)
    }

    public func hide() {
        window?.orderOut(nil)
        isExpanded = false
        selectedIndex = 0
    }

    public var isVisible: Bool { window?.isVisible == true }

    public func moveSelection(_ delta: Int) {
        guard !allCandidates.isEmpty else { return }
        if delta < 0 && selectedIndex == 0 && !isExpanded {
            expandToFullList()
            return
        }
        let count = visibleCandidates.count
        guard count > 0 else { return }
        selectedIndex = max(0, min(count - 1, selectedIndex + delta))
        panelView.reload()
        delegate?.candidatePanel(self, didHighlight: allCandidates[selectedIndex])
    }

    public func expandToFullList() {
        guard allCandidates.count > compactRows else { return }
        isExpanded = true
        panelView.reload()
        layoutWindow()
    }

    /// 左滑等价操作：展开更多候选，已展开时前进一页焦点。
    public func showMore() {
        if !isExpanded && allCandidates.count > compactRows {
            expandToFullList()
        } else {
            moveSelection(1)
        }
        delegate?.candidatePanelDidRequestMore(self)
    }

    public func selectCurrent() {
        guard let candidate = selectedCandidate else { return }
        delegate?.candidatePanel(self, didSelect: candidate, at: selectedIndex)
    }

    public func requestAI(_ action: CandidateAIAction) {
        guard let candidate = selectedCandidate else { return }
        delegate?.candidatePanel(self, didRequestAI: action, for: candidate)
    }

    public func openAIPanel() {
        delegate?.candidatePanelDidRequestAIPanel(self)
    }

    public func cancel() {
        hide()
        delegate?.candidatePanelDidCancel(self)
    }

    public func hoveredIndex(_ index: Int) {
        guard allCandidates.indices.contains(index) else { return }
        selectedIndex = index
        panelView.reload()
    }

    // MARK: - Drawing support

    var displayedRows: [String] { visibleCandidates }
    var currentSelection: Int { selectedIndex }
    var currentStatus: String { statusText }
    var expanded: Bool { isExpanded }

    private func layoutWindow() {
        let rows = visibleCandidates.count
        let height = CGFloat(max(1, rows)) * rowHeight + footerHeight + 12
        window?.setContentSize(NSSize(width: panelWidth, height: height))
        panelView.frame = NSRect(x: 0, y: 0, width: panelWidth, height: height)
        panelView.needsDisplay = true
    }
}

/// 用 draw(_:) 自绘候选行，避免依赖私有候选窗视图层级。
private final class CandidatePanelView: NSView, NSGestureRecognizerDelegate {
    weak var controller: CandidatePanelController?
    private var hoverIndex: Int?
    private var longPressTimer: Timer?
    private var pressIndex: Int?

    private let moreButton = NSButton(title: "更多 ›", target: nil, action: nil)
    private let aiButton = NSButton(title: "AI", target: nil, action: nil)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        moreButton.bezelStyle = .rounded
        moreButton.font = .systemFont(ofSize: 11)
        moreButton.target = self
        moreButton.action = #selector(showMore)
        moreButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(moreButton)

        aiButton.bezelStyle = .rounded
        aiButton.font = .systemFont(ofSize: 11)
        aiButton.target = self
        aiButton.action = #selector(openAI)
        aiButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(aiButton)

        NSLayoutConstraint.activate([
            moreButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            moreButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            aiButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            aiButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])

        let pan = NSPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        addGestureRecognizer(pan)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    func reload() {
        hoverIndex = nil
        updateTrackingAreas()
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        guard let controller else { return }
        for index in controller.displayedRows.indices {
            let rect = rowRect(at: index)
            addTrackingArea(NSTrackingArea(
                rect: rect,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways],
                owner: self,
                userInfo: ["index": index]
            ))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let controller else { return }
        let background = NSColor.windowBackgroundColor.withAlphaComponent(0.96)
        background.setFill()
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10)
        path.fill()
        NSColor.separatorColor.setStroke()
        path.lineWidth = 1
        path.stroke()

        let rows = controller.displayedRows
        let font = NSFont.systemFont(ofSize: 15)
        let smallFont = NSFont.systemFont(ofSize: 11)
        for (index, candidate) in rows.enumerated() {
            let rect = rowRect(at: index)
            if index == controller.currentSelection || index == hoverIndex {
                NSColor.selectedContentBackgroundColor.withAlphaComponent(0.7).setFill()
                NSBezierPath(roundedRect: rect.insetBy(dx: 5, dy: 2), xRadius: 5, yRadius: 5).fill()
            }
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: index == controller.currentSelection
                    ? NSColor.selectedTextColor : NSColor.labelColor
            ]
            NSString(string: "\(index + 1). \(candidate)").draw(
                at: NSPoint(x: rect.minX + 12, y: rect.minY + 7),
                withAttributes: attributes
            )
        }

        let separatorY = bounds.height - 34
        NSColor.separatorColor.setStroke()
        let line = NSBezierPath()
        line.move(to: NSPoint(x: 8, y: separatorY))
        line.line(to: NSPoint(x: bounds.width - 8, y: separatorY))
        line.stroke()

        let status = controller.currentStatus
        if !status.isEmpty {
            NSString(string: status).draw(
                at: NSPoint(x: 12, y: separatorY + 9),
                withAttributes: [.font: smallFont, .foregroundColor: NSColor.systemOrange]
            )
        } else {
            NSString(string: controller.expanded ? "↑ 折叠 · ← 更多 · Enter 选择" : "↑ 展开 · ← 更多 · Enter 选择")
                .draw(at: NSPoint(x: 12, y: separatorY + 9),
                      withAttributes: [.font: smallFont, .foregroundColor: NSColor.secondaryLabelColor])
        }
    }

    private func rowRect(at index: Int) -> NSRect {
        let height: CGFloat = 30
        return NSRect(x: 0, y: bounds.height - 38 - CGFloat(index) * height, width: bounds.width, height: height)
    }

    private func index(at point: NSPoint) -> Int? {
        guard let controller else { return nil }
        for index in controller.displayedRows.indices where rowRect(at: index).contains(point) {
            return index
        }
        return nil
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        hoverIndex = index(at: point)
        needsDisplay = true
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) {
        hoverIndex = nil
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let index = index(at: point) else { return }
        pressIndex = index
        controller?.hoveredIndex(index)
        longPressTimer?.invalidate()
        longPressTimer = Timer.scheduledTimer(
            timeInterval: 0.5,
            target: self,
            selector: #selector(longPressFired),
            userInfo: ["index": index],
            repeats: false
        )
    }

    override func mouseUp(with event: NSEvent) {
        longPressTimer?.invalidate()
        longPressTimer = nil
        defer { pressIndex = nil }
        guard let index = pressIndex else { return }
        let point = convert(event.locationInWindow, from: nil)
        if self.index(at: point) == index {
            controller?.hoveredIndex(index)
            controller?.selectCurrent()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let index = index(at: point) else { return }
        controller?.hoveredIndex(index)
        showActionsMenu(at: point)
    }

    private func showActionsMenu(at point: NSPoint) {
        let menu = NSMenu()
        menu.addItem(withTitle: "润色", action: #selector(aiPolish), keyEquivalent: "")
        menu.addItem(withTitle: "翻译", action: #selector(aiTranslate), keyEquivalent: "")
        menu.addItem(withTitle: "回复", action: #selector(aiReply), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "复制", action: #selector(copyCandidate), keyEquivalent: "")
        menu.addItem(withTitle: "重新生成", action: #selector(aiRegenerate), keyEquivalent: "")
        for item in menu.items { item.target = self }
        menu.popUp(positioning: nil, at: point, in: self)
    }

    @objc private func longPressFired(_ timer: Timer) {
        guard let index = (timer.userInfo as? [String: Int])?["index"] else { return }
        pressIndex = nil
        controller?.hoveredIndex(index)
        showActionsMenu(at: rowRect(at: index).origin)
    }

    @objc private func aiPolish() { controller?.requestAI(.polish) }
    @objc private func aiTranslate() { controller?.requestAI(.translate) }
    @objc private func aiReply() { controller?.requestAI(.reply) }
    @objc private func aiRegenerate() { controller?.requestAI(.regenerate) }
    @objc private func copyCandidate() { controller?.requestAI(.copy) }
    @objc private func showMore() { controller?.showMore() }
    @objc private func openAI() { controller?.openAIPanel() }

    @objc private func handlePan(_ recognizer: NSPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)
        if translation.x < -24 {
            controller?.showMore()
            recognizer.setTranslation(.zero, in: self)
        }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 125: controller?.moveSelection(1)          // ↓
        case 126:                                       // ↑
            if controller?.currentSelection == 0 {
                controller?.expandToFullList()
            } else {
                controller?.moveSelection(-1)
            }
        case 123: controller?.showMore()                // ← 等价于左滑“更多”
        case 36, 76: controller?.selectCurrent()        // Enter
        case 53: controller?.cancel()                   // Esc
        default:
            if event.characters == "\t" { controller?.showMore() }
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
