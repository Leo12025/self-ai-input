import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

private let hotkeyEventTapCallback: CGEventTapCallBack = { _, type, event, refcon in
    if let refcon {
        let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
        manager.handle(cgEvent: event, type: type)
    }
    return Unmanaged.passUnretained(event)
}

/// 全局热键与屏幕边缘热区管理器。
public final class HotkeyManager {
    public typealias Handler = (HotkeyAction) -> Void

    private var comboActions: [HotkeyCombo: HotkeyAction]
    private let handler: Handler
    private let hotzoneEngine = HotzoneEngine(layout: .macOSFloating)
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var lastEdgeTrigger: TimeInterval = 0
    private var dynamicHotzoneEnabled = true

    public init(
        bindings: [HotkeyBinding] = InputConfiguration.default.hotkeys,
        handler: @escaping Handler
    ) {
        var actions: [HotkeyCombo: HotkeyAction] = [:]
        for binding in bindings {
            if let combo = HotkeyCombo.parse(binding.keyCombo) {
                actions[combo] = binding.action
            }
        }
        self.comboActions = actions
        self.handler = handler
    }

    deinit {
        unregister()
    }

    public static func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    @discardableResult
    public func register() -> Bool {
        guard Self.isAccessibilityTrusted(prompt: true) else { return false }
        guard eventTap == nil else { return true }

        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: hotkeyEventTapCallback,
            userInfo: userInfo
        ) else { return false }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        return true
    }

    public func unregister() {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
        if let eventTap, let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    /// 热键绑定可在设置保存后热更新，无需重建 event tap。
    public func updateBindings(_ bindings: [HotkeyBinding]) {
        var actions: [HotkeyCombo: HotkeyAction] = [:]
        for binding in bindings {
            if let combo = HotkeyCombo.parse(binding.keyCombo) {
                actions[combo] = binding.action
            }
        }
        comboActions = actions
    }

    /// 多屏边缘热区的总开关；关闭后保留热键行为。
    public func setDynamicHotzoneEnabled(_ enabled: Bool) {
        dynamicHotzoneEnabled = enabled
    }

    public func action(for keyCombo: String) -> HotkeyAction? {
        guard let combo = HotkeyCombo.parse(keyCombo) else { return nil }
        return comboActions[combo]
    }

    public func dispatch(_ keyCombo: String) {
        guard let action = action(for: keyCombo) else { return }
        handler(action)
    }

    /// 判断归一化坐标是否落在屏幕边缘热区，用于触发 AI 侧栏。
    public func shouldOpenAIPanel(at point: Point) -> Bool {
        guard let zone = hotzoneEngine.zone(at: point) else { return false }
        switch zone {
        case .screenEdgeLeft, .screenEdgeRight, .keyboardEdgeLeft, .keyboardEdgeRight:
            return true
        default:
            return false
        }
    }

    fileprivate func handle(cgEvent: CGEvent, type: CGEventType) {
        switch type {
        case .keyDown:
            handleKeyEvent(cgEvent)
        case .mouseMoved:
            handleMouseMoved(cgEvent)
        default:
            break
        }
    }

    private func handleKeyEvent(_ event: CGEvent) {
        var modifiers: Set<HotkeyModifier> = []
        let flags = event.flags
        if flags.contains(.maskControl) { modifiers.insert(.control) }
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskCommand) { modifiers.insert(.command) }

        let rawKeyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let combo = HotkeyCombo(modifiers: modifiers, key: keyName(for: UInt16(rawKeyCode)))
        guard let action = comboActions[combo] else { return }
        DispatchQueue.main.async { [weak self] in
            self?.handler(action)
        }
    }

    private func handleMouseMoved(_ event: CGEvent) {
        guard dynamicHotzoneEnabled else { return }
        let location = event.location
        let screen = NSScreen.screens.first { $0.frame.contains(location) } ?? NSScreen.main
        guard let screen else { return }
        let now = Date().timeIntervalSince1970
        guard now - lastEdgeTrigger > 1.0 else { return }

        let frame = screen.frame
        guard frame.width > 0, frame.height > 0 else { return }
        let point = Point(
            x: Double((location.x - frame.minX) / frame.width),
            y: Double(1 - (location.y - frame.minY) / frame.height)
        )

        guard shouldOpenAIPanel(at: point) else { return }
        lastEdgeTrigger = now
        DispatchQueue.main.async { [weak self] in
            self?.handler(.aiPanel)
        }
    }

    private func keyName(for keyCode: UInt16) -> String {
        switch keyCode {
        case 0: return "a"
        case 1: return "s"
        case 2: return "d"
        case 3: return "f"
        case 4: return "h"
        case 5: return "g"
        case 6: return "z"
        case 7: return "x"
        case 8: return "c"
        case 9: return "v"
        case 11: return "b"
        case 12: return "q"
        case 13: return "w"
        case 14: return "e"
        case 15: return "r"
        case 16: return "y"
        case 17: return "t"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 35: return "p"
        case 38: return "j"
        case 40: return "k"
        case 49: return "space"
        default: return "key\(keyCode)"
        }
    }
}
