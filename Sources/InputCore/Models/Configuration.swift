import Foundation

public enum ExpansionMode: String, Codable, Sendable {
    case immediate
    case afterDelimiter
}

public struct Phrase: Codable, Hashable, Sendable {
    public let id: String
    public var keyword: String
    public var expansion: String
    public var group: String
    public var isEnabled: Bool
    public var expansionMode: ExpansionMode
    /// `true` 时 `keyword` 作为正则表达式匹配输入缓冲区。
    public var isRegex: Bool

    public init(
        id: String = UUID().uuidString,
        keyword: String,
        expansion: String,
        group: String = "默认",
        isEnabled: Bool = true,
        expansionMode: ExpansionMode = .immediate,
        isRegex: Bool = false
    ) {
        self.id = id
        self.keyword = keyword
        self.expansion = expansion
        self.group = group
        self.isEnabled = isEnabled
        self.expansionMode = expansionMode
        self.isRegex = isRegex
    }

    private enum CodingKeys: String, CodingKey {
        case id, keyword, expansion, group, isEnabled, expansionMode, isRegex
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        keyword = try container.decodeIfPresent(String.self, forKey: .keyword) ?? ""
        expansion = try container.decodeIfPresent(String.self, forKey: .expansion) ?? ""
        group = try container.decodeIfPresent(String.self, forKey: .group) ?? "默认"
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        expansionMode = try container.decodeIfPresent(ExpansionMode.self, forKey: .expansionMode) ?? .immediate
        isRegex = try container.decodeIfPresent(Bool.self, forKey: .isRegex) ?? false
    }
}

public enum HotkeyAction: String, Codable, Sendable {
    case askAI
    case voice
    case aiPanel
    case privacyMode
    case switchPersona
}

public struct HotkeyBinding: Codable, Hashable, Sendable {
    public let id: String
    public var keyCombo: String
    public var action: HotkeyAction

    public init(id: String = UUID().uuidString, keyCombo: String, action: HotkeyAction) {
        self.id = id
        self.keyCombo = keyCombo
        self.action = action
    }
}

public enum Tone: String, Codable, Sendable {
    case concise
    case formal
    case relaxed
    case empathetic
    case detailed
}

public struct GestureConfiguration: Codable, Sendable, Equatable {
    public var longPressThreshold: TimeInterval
    public var dynamicHotzoneEnabled: Bool
    public var swipeDeleteEnabled: Bool
    /// 平台层据此触发触感反馈，核心层只保存开关。
    public var hapticsEnabled: Bool
    /// 平台层据此显示按键气泡。
    public var keyPopupEnabled: Bool
    /// 平台层据此启用 QuickPath 滑行输入。
    public var quickPathEnabled: Bool

    public init(
        longPressThreshold: TimeInterval = 0.5,
        dynamicHotzoneEnabled: Bool = true,
        swipeDeleteEnabled: Bool = true,
        hapticsEnabled: Bool = true,
        keyPopupEnabled: Bool = true,
        quickPathEnabled: Bool = true
    ) {
        self.longPressThreshold = longPressThreshold
        self.dynamicHotzoneEnabled = dynamicHotzoneEnabled
        self.swipeDeleteEnabled = swipeDeleteEnabled
        self.hapticsEnabled = hapticsEnabled
        self.keyPopupEnabled = keyPopupEnabled
        self.quickPathEnabled = quickPathEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case longPressThreshold, dynamicHotzoneEnabled, swipeDeleteEnabled
        case hapticsEnabled, keyPopupEnabled, quickPathEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        longPressThreshold = try container.decodeIfPresent(TimeInterval.self, forKey: .longPressThreshold) ?? 0.5
        dynamicHotzoneEnabled = try container.decodeIfPresent(Bool.self, forKey: .dynamicHotzoneEnabled) ?? true
        swipeDeleteEnabled = try container.decodeIfPresent(Bool.self, forKey: .swipeDeleteEnabled) ?? true
        hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        keyPopupEnabled = try container.decodeIfPresent(Bool.self, forKey: .keyPopupEnabled) ?? true
        quickPathEnabled = try container.decodeIfPresent(Bool.self, forKey: .quickPathEnabled) ?? true
    }
}

public struct AIConfiguration: Codable, Sendable, Equatable {
    public var provider: String
    public var model: String
    public var tone: Tone
    public var cloudEnabled: Bool
    public var endpointURL: String?
    public var apiKeyEnvironmentVariable: String?
    /// 多 provider 模式下当前使用的 provider id；为空时走 legacy endpointURL。
    public var activeProviderID: String?
    public var providers: [AIProvider]
    /// `/查资料` 等联网研究命令使用的独立端点。
    public var researchEndpointURL: String?
    /// 云端失败时是否允许调用方切换到 LocalAIService。
    public var localFallbackEnabled: Bool

    public init(
        provider: String = "mock",
        model: String = "default",
        tone: Tone = .concise,
        cloudEnabled: Bool = true,
        endpointURL: String? = nil,
        apiKeyEnvironmentVariable: String? = "INPUT_METHOD_AI_API_KEY",
        activeProviderID: String? = nil,
        providers: [AIProvider] = [],
        researchEndpointURL: String? = nil,
        localFallbackEnabled: Bool = true
    ) {
        self.provider = provider
        self.model = model
        self.tone = tone
        self.cloudEnabled = cloudEnabled
        self.endpointURL = endpointURL
        self.apiKeyEnvironmentVariable = apiKeyEnvironmentVariable
        self.activeProviderID = activeProviderID
        self.providers = providers
        self.researchEndpointURL = researchEndpointURL
        self.localFallbackEnabled = localFallbackEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case provider, model, tone, cloudEnabled, endpointURL, apiKeyEnvironmentVariable
        case activeProviderID, providers, researchEndpointURL, localFallbackEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        provider = try container.decodeIfPresent(String.self, forKey: .provider) ?? "mock"
        model = try container.decodeIfPresent(String.self, forKey: .model) ?? "default"
        tone = try container.decodeIfPresent(Tone.self, forKey: .tone) ?? .concise
        cloudEnabled = try container.decodeIfPresent(Bool.self, forKey: .cloudEnabled) ?? true
        endpointURL = try container.decodeIfPresent(String.self, forKey: .endpointURL)
        apiKeyEnvironmentVariable = try container.decodeIfPresent(String.self, forKey: .apiKeyEnvironmentVariable)
            ?? "INPUT_METHOD_AI_API_KEY"
        activeProviderID = try container.decodeIfPresent(String.self, forKey: .activeProviderID)
        providers = try container.decodeIfPresent([AIProvider].self, forKey: .providers) ?? []
        researchEndpointURL = try container.decodeIfPresent(String.self, forKey: .researchEndpointURL)
        localFallbackEnabled = try container.decodeIfPresent(Bool.self, forKey: .localFallbackEnabled) ?? true
    }
}

public enum SensitiveCategory: String, Codable, Sendable, Equatable {
    case password
    case verificationCode
    case idCard
    case bankCard
}

public struct PrivacyConfiguration: Codable, Sendable, Equatable {
    public var sensitiveFieldProtection: Bool
    public var blockedCategories: [SensitiveCategory]
    public var clipboardProtection: Bool
    public var privacyModeEnabled: Bool
    /// 发送前是否对身份证/银行卡/手机号/邮箱做脱敏。
    public var redactBeforeSend: Bool
    /// 是否允许把应用名/姓名等写入会话上下文。
    public var sessionContextEnabled: Bool

    public init(
        sensitiveFieldProtection: Bool = true,
        blockedCategories: [SensitiveCategory] = [.password, .verificationCode, .idCard, .bankCard],
        clipboardProtection: Bool = true,
        privacyModeEnabled: Bool = false,
        redactBeforeSend: Bool = true,
        sessionContextEnabled: Bool = true
    ) {
        self.sensitiveFieldProtection = sensitiveFieldProtection
        self.blockedCategories = blockedCategories
        self.clipboardProtection = clipboardProtection
        self.privacyModeEnabled = privacyModeEnabled
        self.redactBeforeSend = redactBeforeSend
        self.sessionContextEnabled = sessionContextEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case sensitiveFieldProtection, blockedCategories, clipboardProtection, privacyModeEnabled
        case redactBeforeSend, sessionContextEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sensitiveFieldProtection = try container.decodeIfPresent(Bool.self, forKey: .sensitiveFieldProtection) ?? true
        blockedCategories = try container.decodeIfPresent([SensitiveCategory].self, forKey: .blockedCategories)
            ?? [.password, .verificationCode, .idCard, .bankCard]
        clipboardProtection = try container.decodeIfPresent(Bool.self, forKey: .clipboardProtection) ?? true
        privacyModeEnabled = try container.decodeIfPresent(Bool.self, forKey: .privacyModeEnabled) ?? false
        redactBeforeSend = try container.decodeIfPresent(Bool.self, forKey: .redactBeforeSend) ?? true
        sessionContextEnabled = try container.decodeIfPresent(Bool.self, forKey: .sessionContextEnabled) ?? true
    }
}

public struct InputConfiguration: Codable, Sendable, Equatable {
    public var schemaVersion: Int
    public var phrases: [Phrase]
    public var hotkeys: [HotkeyBinding]
    public var gesture: GestureConfiguration
    public var ai: AIConfiguration
    public var privacy: PrivacyConfiguration
    public var sceneProfiles: [SceneProfile]
    /// 触发短语的前缀，例如 "/"；为空时保持旧行为。
    public var phrasePrefix: String
    public var customVariables: [String: String]
    public var scripts: [InputScript]
    public var cloudDictionary: CloudDictionaryConfiguration
    public var userDictionary: UserDictionaryConfiguration
    public var multimodal: MultimodalConfiguration

    public init(
        schemaVersion: Int = 1,
        phrases: [Phrase] = InputConfiguration.defaultPhrases,
        hotkeys: [HotkeyBinding] = InputConfiguration.defaultHotkeys,
        gesture: GestureConfiguration = GestureConfiguration(),
        ai: AIConfiguration = AIConfiguration(),
        privacy: PrivacyConfiguration = PrivacyConfiguration(),
        sceneProfiles: [SceneProfile] = InputConfiguration.defaultSceneProfiles,
        phrasePrefix: String = "",
        customVariables: [String: String] = [:],
        scripts: [InputScript] = [],
        cloudDictionary: CloudDictionaryConfiguration = .default,
        userDictionary: UserDictionaryConfiguration = .default,
        multimodal: MultimodalConfiguration = .default
    ) {
        self.schemaVersion = schemaVersion
        self.phrases = phrases
        self.hotkeys = hotkeys
        self.gesture = gesture
        self.ai = ai
        self.privacy = privacy
        self.sceneProfiles = sceneProfiles
        self.phrasePrefix = phrasePrefix
        self.customVariables = customVariables
        self.scripts = scripts
        self.cloudDictionary = cloudDictionary
        self.userDictionary = userDictionary
        self.multimodal = multimodal
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, phrases, hotkeys, gesture, ai, privacy, sceneProfiles
        case phrasePrefix, customVariables, scripts, cloudDictionary, userDictionary, multimodal
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        phrases = try container.decodeIfPresent([Phrase].self, forKey: .phrases) ?? InputConfiguration.defaultPhrases
        hotkeys = try container.decodeIfPresent([HotkeyBinding].self, forKey: .hotkeys) ?? InputConfiguration.defaultHotkeys
        gesture = try container.decodeIfPresent(GestureConfiguration.self, forKey: .gesture) ?? GestureConfiguration()
        ai = try container.decodeIfPresent(AIConfiguration.self, forKey: .ai) ?? AIConfiguration()
        privacy = try container.decodeIfPresent(PrivacyConfiguration.self, forKey: .privacy) ?? PrivacyConfiguration()
        sceneProfiles = try container.decodeIfPresent([SceneProfile].self, forKey: .sceneProfiles)
            ?? InputConfiguration.defaultSceneProfiles
        phrasePrefix = try container.decodeIfPresent(String.self, forKey: .phrasePrefix) ?? ""
        customVariables = try container.decodeIfPresent([String: String].self, forKey: .customVariables) ?? [:]
        scripts = try container.decodeIfPresent([InputScript].self, forKey: .scripts) ?? []
        cloudDictionary = try container.decodeIfPresent(CloudDictionaryConfiguration.self, forKey: .cloudDictionary) ?? .default
        userDictionary = try container.decodeIfPresent(UserDictionaryConfiguration.self, forKey: .userDictionary) ?? .default
        multimodal = try container.decodeIfPresent(MultimodalConfiguration.self, forKey: .multimodal) ?? .default
    }

    public static let `default` = InputConfiguration()

    public static let defaultPhrases: [Phrase] = [
        Phrase(keyword: "yx1", expansion: "已收到，今天下班前回复", group: "工作"),
        Phrase(keyword: "ysd", expansion: "已收到，谢谢", group: "聊天"),
        Phrase(keyword: "hq1", expansion: "好的，我马上处理 {cursor}，稍后同步结果。", group: "工作")
    ]

    public static let defaultHotkeys: [HotkeyBinding] = [
        HotkeyBinding(keyCombo: "ctrl+shift+a", action: .askAI),
        HotkeyBinding(keyCombo: "ctrl+shift+v", action: .voice),
        HotkeyBinding(keyCombo: "ctrl+shift+p", action: .privacyMode),
        HotkeyBinding(keyCombo: "ctrl+shift+s", action: .switchPersona)
    ]

    public static let defaultSceneProfiles: [SceneProfile] = [
        SceneProfile(
            id: "code",
            name: "编程",
            appIdentifiers: ["com.microsoft.VSCode", "com.apple.dt.Xcode", "com.jetbrains.*"],
            phraseGroup: "编程",
            tone: .concise,
            aiCommands: ["/码", "/查"]
        ),
        SceneProfile(
            id: "chat",
            name: "聊天",
            appIdentifiers: ["com.tencent.xin", "com.apple.MobileSMS", "com.whatsapp", "com.slack"],
            phraseGroup: "聊天",
            tone: .relaxed,
            aiCommands: ["/高情商", "/写"]
        ),
        SceneProfile(
            id: "work",
            name: "工作",
            appIdentifiers: ["com.apple.mail", "com.microsoft.Word", "com.microsoft.Excel"],
            phraseGroup: "工作",
            tone: .formal,
            aiCommands: ["/写", "/总结", "/翻译"]
        )
    ]
}
