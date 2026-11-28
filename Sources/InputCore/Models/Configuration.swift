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

    public init(
        id: String = UUID().uuidString,
        keyword: String,
        expansion: String,
        group: String = "默认",
        isEnabled: Bool = true,
        expansionMode: ExpansionMode = .immediate
    ) {
        self.id = id
        self.keyword = keyword
        self.expansion = expansion
        self.group = group
        self.isEnabled = isEnabled
        self.expansionMode = expansionMode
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
}

public struct GestureConfiguration: Codable, Sendable {
    public var longPressThreshold: TimeInterval
    public var dynamicHotzoneEnabled: Bool
    public var swipeDeleteEnabled: Bool

    public init(
        longPressThreshold: TimeInterval = 0.5,
        dynamicHotzoneEnabled: Bool = true,
        swipeDeleteEnabled: Bool = true
    ) {
        self.longPressThreshold = longPressThreshold
        self.dynamicHotzoneEnabled = dynamicHotzoneEnabled
        self.swipeDeleteEnabled = swipeDeleteEnabled
    }
}

public struct AIConfiguration: Codable, Sendable {
    public var provider: String
    public var model: String
    public var tone: Tone
    public var cloudEnabled: Bool
    public var endpointURL: String?
    public var apiKeyEnvironmentVariable: String?

    public init(
        provider: String = "mock",
        model: String = "default",
        tone: Tone = .concise,
        cloudEnabled: Bool = true,
        endpointURL: String? = nil,
        apiKeyEnvironmentVariable: String? = "INPUT_METHOD_AI_API_KEY"
    ) {
        self.provider = provider
        self.model = model
        self.tone = tone
        self.cloudEnabled = cloudEnabled
        self.endpointURL = endpointURL
        self.apiKeyEnvironmentVariable = apiKeyEnvironmentVariable
    }
}

public enum SensitiveCategory: String, Codable, Sendable, Equatable {
    case password
    case verificationCode
    case idCard
    case bankCard
}

public struct PrivacyConfiguration: Codable, Sendable {
    public var sensitiveFieldProtection: Bool
    public var blockedCategories: [SensitiveCategory]
    public var clipboardProtection: Bool
    public var privacyModeEnabled: Bool

    public init(
        sensitiveFieldProtection: Bool = true,
        blockedCategories: [SensitiveCategory] = [.password, .verificationCode, .idCard, .bankCard],
        clipboardProtection: Bool = true,
        privacyModeEnabled: Bool = false
    ) {
        self.sensitiveFieldProtection = sensitiveFieldProtection
        self.blockedCategories = blockedCategories
        self.clipboardProtection = clipboardProtection
        self.privacyModeEnabled = privacyModeEnabled
    }
}

public struct InputConfiguration: Codable, Sendable {
    public var schemaVersion: Int
    public var phrases: [Phrase]
    public var hotkeys: [HotkeyBinding]
    public var gesture: GestureConfiguration
    public var ai: AIConfiguration
    public var privacy: PrivacyConfiguration
    public var sceneProfiles: [SceneProfile]

    public init(
        schemaVersion: Int = 1,
        phrases: [Phrase] = InputConfiguration.defaultPhrases,
        hotkeys: [HotkeyBinding] = InputConfiguration.defaultHotkeys,
        gesture: GestureConfiguration = GestureConfiguration(),
        ai: AIConfiguration = AIConfiguration(),
        privacy: PrivacyConfiguration = PrivacyConfiguration(),
        sceneProfiles: [SceneProfile] = InputConfiguration.defaultSceneProfiles
    ) {
        self.schemaVersion = schemaVersion
        self.phrases = phrases
        self.hotkeys = hotkeys
        self.gesture = gesture
        self.ai = ai
        self.privacy = privacy
        self.sceneProfiles = sceneProfiles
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
