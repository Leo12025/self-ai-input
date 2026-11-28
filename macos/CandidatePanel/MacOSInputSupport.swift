import AppKit
import Foundation
import InputMethodKit

/// 输入法进程内的共享路径、上下文读取与 AI 执行入口。
/// 只依赖 InputCore 公开 API，不修改核心层。
enum MacInputSupport {
    static let configurationDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("InputMethodProduct", isDirectory: true)
    }()

    static let userDictionary = UserDictionaryStore(directory: configurationDirectory)
    static let secretStore = KeychainSecretStore()

    static func makeConfigManager(sessionContextStore: SessionContextStore? = nil) -> ConfigManager {
        ConfigManager(
            store: FileConfigStore(directory: configurationDirectory),
            sessionContextStore: sessionContextStore
        )
    }
}

extension Notification.Name {
    /// 输入法拦截敏感字段时通知菜单栏更新状态（同一用户的分布式通知，无需额外 entitlement）。
    static let macPrivacyBlocked = Notification.Name("com.leo12025.inputmethod.privacy.blocked")
    static let macPrivacyStatusCleared = Notification.Name("com.leo12025.inputmethod.privacy.cleared")
    static let macPersonaChanged = Notification.Name("com.leo12025.inputmethod.persona.changed")
}

struct MacInputContext {
    var precedingText: String?
    var appIdentifier: String?
    var selectedText: String?
    var fieldType: String?
}

/// 从 IMK client 读取插入点前文与选中文本；不使用剪贴板。
func currentMacInputContext(client: IMKTextInput?) -> MacInputContext {
    guard let client else {
        return MacInputContext(appIdentifier: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
    }
    let selectedRange = client.selectedRange()
    let caretLocation = max(0, min(selectedRange.location, selectedRange.location + selectedRange.length))
    let lookBehind = 160
    var preceding: String?
    if caretLocation > 0 {
        let start = max(0, caretLocation - lookBehind)
        preceding = client.string(
            from: NSRange(location: start, length: caretLocation - start),
            actualRange: nil
        )
    }
    var selection: String?
    if selectedRange.length > 0 {
        selection = client.attributedSubstring(from: selectedRange).string
    }
    let appIdentifier = client.bundleIdentifier()
        ?? NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    return MacInputContext(
        precedingText: preceding,
        appIdentifier: appIdentifier,
        selectedText: selection,
        fieldType: nil
    )
}

enum MacAIOutcome {
    case success(AIResult, usedFallback: Bool)
    case blocked(SensitiveCategory)
    case failed(String)
}

/// 输入法侧 AI 执行器：隐私检测、脱敏、会话上下文、场景语气、失败后备统一处理。
final class MacAICoordinator {
    private let configManager: ConfigManager
    private let sessionContextStore: SessionContextStore

    init(
        configManager: ConfigManager = MacInputSupport.makeConfigManager(),
        sessionContextStore: SessionContextStore = SessionContextStore()
    ) {
        self.configManager = configManager
        self.sessionContextStore = sessionContextStore
    }

    func configuration(forceRefresh: Bool = false) async -> InputConfiguration {
        (try? await configManager.load(forceRefresh: forceRefresh)) ?? .default
    }

    func clearSessionContext() async {
        await sessionContextStore.clear()
        _ = try? await configManager.clearSessionContext()
    }

    func detectFieldType(
        text: String,
        precedingText: String?,
        appIdentifier: String?
    ) -> String? {
        let combined = [precedingText ?? "", text].joined(separator: " ")
        return FieldTypeDetector.detect(text: combined, appIdentifier: appIdentifier)
    }

    func privacyDecision(
        text: String,
        precedingText: String?,
        appIdentifier: String?,
        fieldType: String?,
        configuration: InputConfiguration
    ) -> PrivacyDecision {
        let detected = detectFieldType(
            text: text,
            precedingText: precedingText,
            appIdentifier: appIdentifier
        )
        return PrivacyGuard(configuration: configuration.privacy).canUseCloud(
            text: text,
            fieldType: fieldType,
            detectedFieldType: detected
        )
    }

    @discardableResult
    func postBlocked(_ category: SensitiveCategory) -> String {
        let text = "隐私拦截：\(Self.categoryTitle(category))，已阻止云端处理"
        DistributedNotificationCenter.default().postNotificationName(
            .macPrivacyBlocked,
            object: nil,
            userInfo: ["category": category.rawValue],
            deliverImmediately: true
        )
        return text
    }

    func run(
        command: AICommand,
        text: String,
        selection: String? = nil,
        precedingText: String? = nil,
        appIdentifier: String? = nil,
        fieldType: String? = nil
    ) async -> MacAIOutcome {
        let configuration = await configuration()
        let effectiveFieldType = configuration.privacy.privacyModeEnabled ? "password" : fieldType
        let decision = privacyDecision(
            text: text,
            precedingText: precedingText,
            appIdentifier: appIdentifier,
            fieldType: effectiveFieldType,
            configuration: configuration
        )
        if !decision.allowed, let category = decision.blockedCategory {
            _ = postBlocked(category)
            // 隐私拦截时不访问网络；只使用确定性本地后备，并在结果里明确提示。
            return await runFallback(
                command: command,
                text: text,
                selection: selection,
                configuration: configuration,
                blocked: category
            )
        }

        let sceneEngine = SceneProfileEngine(profiles: configuration.sceneProfiles)
        var context = AIContext(
            text: text,
            selection: selection,
            appIdentifier: appIdentifier
        )
        let applied = sceneEngine.apply(to: command, context: context, appIdentifier: appIdentifier)
        let effectiveCommand = applied.command
        context = applied.context
        if sceneEngine.profile(for: appIdentifier).id == "default" {
            context.tone = configuration.ai.tone
        }

        let redactedCommand = configuration.privacy.redactBeforeSend
            ? Self.redacted(effectiveCommand)
            : effectiveCommand
        if configuration.privacy.redactBeforeSend {
            context.text = Redactor.redact(context.text)
            context.selection = context.selection.map(Redactor.redact)
        }
        if configuration.privacy.sessionContextEnabled {
            context.text = await sessionContextStore.apply(to: context.text)
        }

        let service = AIServiceFactory.makeService(
            configuration: configuration.ai,
            secrets: MacInputSupport.secretStore
        )
        do {
            let result = try await service.run(redactedCommand, context: context)
            return .success(result, usedFallback: false)
        } catch {
            return await runFallback(
                command: effectiveCommand,
                text: text,
                selection: selection,
                configuration: configuration,
                blocked: nil
            )
        }
    }

    private func runFallback(
        command: AICommand,
        text: String,
        selection: String?,
        configuration: InputConfiguration,
        blocked: SensitiveCategory?
    ) async -> MacAIOutcome {
        let service = AIServiceFactory.makeFallbackService(configuration: configuration.ai)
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
            var result = try await service.run(command, context: context)
            if let blocked {
                result = AIResult(
                    text: "[\(Self.categoryTitle(blocked))·离线]\n\(result.text)",
                    suggestions: result.suggestions
                )
            }
            return .success(result, usedFallback: true)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private static func redacted(_ command: AICommand) -> AICommand {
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

    static func categoryTitle(_ category: SensitiveCategory) -> String {
        switch category {
        case .password: return "密码字段"
        case .verificationCode: return "验证码字段"
        case .idCard: return "身份证字段"
        case .bankCard: return "银行卡字段"
        }
    }
}

/// 把隐私/脱敏/后备逻辑包装成 AICommandServicing，供 ScriptEngine 复用。
final class MacCoordinatorAIService: AICommandServicing, @unchecked Sendable {
    private let coordinator: MacAICoordinator
    private let text: String
    private let selection: String?
    private let precedingText: String?
    private let appIdentifier: String?

    init(
        coordinator: MacAICoordinator,
        text: String,
        selection: String?,
        precedingText: String?,
        appIdentifier: String?
    ) {
        self.coordinator = coordinator
        self.text = text
        self.selection = selection
        self.precedingText = precedingText
        self.appIdentifier = appIdentifier
    }

    func run(_ command: AICommand, context: AIContext) async throws -> AIResult {
        let outcome = await coordinator.run(
            command: command,
            text: context.text.isEmpty ? text : context.text,
            selection: context.selection ?? selection,
            precedingText: precedingText,
            appIdentifier: context.appIdentifier ?? appIdentifier
        )
        switch outcome {
        case .success(let result, _): return result
        case .blocked(let category): throw MacCoordinatorServiceError.blocked(category)
        case .failed(let message): throw MacCoordinatorServiceError.failed(message)
        }
    }
}

enum MacCoordinatorServiceError: LocalizedError {
    case blocked(SensitiveCategory)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .blocked(let category): return "隐私拦截：\(MacAICoordinator.categoryTitle(category))"
        case .failed(let message): return message
        }
    }
}

/// AppKit 触感反馈封装；配置关闭时不产生反馈。
enum MacHaptics {
    static func tap(enabled: Bool) {
        guard enabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(
            .alignment,
            performanceTime: .now
        )
    }
}

/// 只写剪贴板，不读取剪贴板内容（配合 clipboardProtection）。
enum MacClipboard {
    static func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
