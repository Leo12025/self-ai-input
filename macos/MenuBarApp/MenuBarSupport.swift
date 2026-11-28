import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

extension Notification.Name {
    static let macPrivacyBlocked = Notification.Name("com.leo12025.inputmethod.privacy.blocked")
    static let macPrivacyStatusCleared = Notification.Name("com.leo12025.inputmethod.privacy.cleared")
    static let macPersonaChanged = Notification.Name("com.leo12025.inputmethod.persona.changed")
}

final class MenuBarAIExecutor {
    private let configManager: ConfigManager
    private let sessionContextStore: SessionContextStore
    private let secrets = KeychainSecretStore()

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("InputMethodProduct", isDirectory: true)
        let session = SessionContextStore()
        self.sessionContextStore = session
        self.configManager = ConfigManager(
            store: FileConfigStore(directory: directory),
            sessionContextStore: session
        )
    }

    func configuration(forceRefresh: Bool = false) async -> InputConfiguration {
        (try? await configManager.load(forceRefresh: forceRefresh)) ?? .default
    }

    func clearSessionContext() async {
        await sessionContextStore.clear()
        _ = try? await configManager.clearSessionContext()
    }

    func detectFieldType(text: String, precedingText: String?, appIdentifier: String?) -> String? {
        FieldTypeDetector.detect(
            text: [precedingText ?? "", text].joined(separator: " "),
            appIdentifier: appIdentifier
        )
    }

    func run(
        command: AICommand,
        text: String,
        selection: String? = nil,
        precedingText: String? = nil,
        appIdentifier: String? = nil
    ) async -> MenuAIOutcome {
        let configuration = await configuration()
        let detected = detectFieldType(
            text: text,
            precedingText: precedingText,
            appIdentifier: appIdentifier
        )
        let fieldType = configuration.privacy.privacyModeEnabled ? "password" : nil
        let decision = PrivacyGuard(configuration: configuration.privacy).canUseCloud(
            text: text,
            fieldType: fieldType,
            detectedFieldType: detected
        )
        if !decision.allowed, let category = decision.blockedCategory {
            postBlocked(category)
            return await fallback(
                command: command,
                text: text,
                selection: selection,
                configuration: configuration,
                blocked: category
            )
        }

        let sceneEngine = SceneProfileEngine(profiles: configuration.sceneProfiles)
        let applied = sceneEngine.apply(
            to: command,
            context: AIContext(text: text, selection: selection, appIdentifier: appIdentifier),
            appIdentifier: appIdentifier
        )
        var context = applied.context
        if sceneEngine.profile(for: appIdentifier).id == "default" {
            context.tone = configuration.ai.tone
        }
        let redactedCommand = configuration.privacy.redactBeforeSend
            ? Self.redact(applied.command)
            : applied.command
        if configuration.privacy.redactBeforeSend {
            context.text = Redactor.redact(context.text)
            context.selection = context.selection.map(Redactor.redact)
        }
        if configuration.privacy.sessionContextEnabled {
            context.text = await sessionContextStore.apply(to: context.text)
        }

        let service = AIServiceFactory.makeService(configuration: configuration.ai, secrets: secrets)
        do {
            return .success(try await service.run(redactedCommand, context: context), usedFallback: false)
        } catch {
            return await fallback(
                command: applied.command,
                text: text,
                selection: selection,
                configuration: configuration,
                blocked: nil
            )
        }
    }

    private func fallback(
        command: AICommand,
        text: String,
        selection: String?,
        configuration: InputConfiguration,
        blocked: SensitiveCategory?
    ) async -> MenuAIOutcome {
        var context = AIContext(
            text: configuration.privacy.redactBeforeSend ? Redactor.redact(text) : text,
            selection: configuration.privacy.redactBeforeSend ? selection.map(Redactor.redact) : selection,
            appIdentifier: nil,
            tone: configuration.ai.tone
        )
        if configuration.privacy.sessionContextEnabled {
            context.text = await sessionContextStore.apply(to: context.text)
        }
        do {
            var result = try await AIServiceFactory
                .makeFallbackService(configuration: configuration.ai)
                .run(command, context: context)
            if let blocked {
                result = AIResult(
                    text: "[\(Self.title(blocked))·离线]\n\(result.text)",
                    suggestions: result.suggestions
                )
            }
            return .success(result, usedFallback: true)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private func postBlocked(_ category: SensitiveCategory) {
        DistributedNotificationCenter.default().postNotificationName(
            .macPrivacyBlocked,
            object: nil,
            userInfo: ["category": category.rawValue],
            deliverImmediately: true
        )
    }

    private static func redact(_ command: AICommand) -> AICommand {
        switch command {
        case .translate(let text): return .translate(Redactor.redact(text))
        case .polish(let text, let tone): return .polish(Redactor.redact(text), tone: tone)
        case .reply(let text, let tone): return .reply(Redactor.redact(text), tone: tone)
        case .summarize(let text): return .summarize(Redactor.redact(text))
        case .code(let text): return .code(Redactor.redact(text))
        case .ask(let text, let tone): return .ask(Redactor.redact(text), tone: tone)
        case .continue(let text, let tone): return .continue(Redactor.redact(text), tone: tone)
        case .research(let text, let tone): return .research(Redactor.redact(text), tone: tone)
        }
    }

    static func title(_ category: SensitiveCategory) -> String {
        switch category {
        case .password: return "密码字段"
        case .verificationCode: return "验证码字段"
        case .idCard: return "身份证字段"
        case .bankCard: return "银行卡字段"
        }
    }
}

enum MenuAIOutcome {
    case success(AIResult, usedFallback: Bool)
    case blocked(SensitiveCategory)
    case failed(String)
}

/// 通过辅助功能读取选中文本/前文并写回文本，不读取剪贴板。
enum MenuTextAccess {
    struct Snapshot {
        var value: String
        var selectedText: String?
        var precedingText: String?
        var appIdentifier: String?
    }

    static func snapshot() -> Snapshot {
        let appIdentifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        guard let element = focusedElement() else {
            return Snapshot(value: "", selectedText: nil, precedingText: nil, appIdentifier: appIdentifier)
        }
        let value = stringAttribute(kAXValueAttribute as CFString, element: element) ?? ""
        let range = rangeAttribute(element) ?? NSRange(location: value.utf16.count, length: 0)
        let selected = stringAttribute(kAXSelectedTextAttribute as CFString, element: element)
        let location = min(max(0, range.location), value.utf16.count)
        let preceding = location > 0
            ? (value as NSString).substring(with: NSRange(location: 0, length: location))
            : ""
        return Snapshot(
            value: value,
            selectedText: selected?.isEmpty == false ? selected : nil,
            precedingText: preceding.isEmpty ? nil : String(preceding.suffix(160)),
            appIdentifier: appIdentifier
        )
    }

    struct Target {
        let element: AXUIElement?
        let snapshot: Snapshot
    }

    static func capture() -> Target {
        Target(element: focusedElement(), snapshot: snapshot())
    }

    @discardableResult
    static func insert(_ text: String, replaceSelection: Bool) -> Bool {
        insert(text, into: capture(), replaceSelection: replaceSelection)
    }

    /// clipboardProtection 开启时不允许模拟 Cmd+V 写回，只能由用户手动粘贴。
    @discardableResult
    static func insert(
        _ text: String,
        into target: Target,
        replaceSelection: Bool,
        allowClipboardFallback: Bool = true
    ) -> Bool {
        guard let element = target.element else {
            return allowClipboardFallback ? pasteFallback(text) : false
        }
        let value = stringAttribute(kAXValueAttribute as CFString, element: element) ?? ""
        let range = rangeAttribute(element) ?? NSRange(location: value.utf16.count, length: 0)
        let location = min(max(0, range.location), value.utf16.count)
        let length = replaceSelection ? min(max(0, range.length), value.utf16.count - location) : 0
        let targetRange = NSRange(location: location, length: length)
        let replaced = (value as NSString).replacingCharacters(in: targetRange, with: text)
        let status = AXUIElementSetAttributeValue(
            element,
            kAXValueAttribute as CFString,
            replaced as CFTypeRef
        )
        if status == .success {
            let newLocation = location + text.utf16.count
            let selection = NSValue(range: NSRange(location: newLocation, length: 0))
            _ = AXUIElementSetAttributeValue(
                element,
                kAXSelectedTextRangeAttribute as CFString,
                selection as CFTypeRef
            )
            return true
        }
        return allowClipboardFallback ? pasteFallback(text) : false
    }

    static func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private static func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            system,
            kAXFocusedUIElementAttribute as CFString,
            &value
        )
        guard status == .success, let value else { return nil }
        return unsafeBitCast(value, to: AXUIElement.self)
    }

    private static func stringAttribute(_ name: CFString, element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, name, &value)
        guard status == .success else { return nil }
        return value as? String
    }

    private static func rangeAttribute(_ element: AXUIElement) -> NSRange? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextRangeAttribute as CFString,
            &value
        )
        guard status == .success, let number = value as? NSValue else { return nil }
        return number.rangeValue
    }

    private static func pasteFallback(_ text: String) -> Bool {
        // 不读取剪贴板；仅在 AX 写回失败时写入并模拟 Cmd+V。
        copy(text)
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 8, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 8, keyDown: false)
        else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }
}
