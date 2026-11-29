import Foundation

/// 语音或 OCR 的输入来源。
public enum RecognitionSource: String, Codable, Sendable, Equatable {
    case speech
    case clipboardImage
    case imageFile
    case screenSelection
    case photoLibrary
    case camera
}

/// 语音/OCR 的识别结果，平台层统一送入 AI 面板。
public struct RecognitionResult: Codable, Sendable, Equatable {
    public let text: String
    public let source: RecognitionSource
    public let localeIdentifier: String
    public let confidence: Double?
    public let createdAt: Date

    public init(
        text: String,
        source: RecognitionSource,
        localeIdentifier: String = Locale.current.identifier,
        confidence: Double? = nil,
        createdAt: Date = Date()
    ) {
        self.text = text
        self.source = source
        self.localeIdentifier = localeIdentifier
        self.confidence = confidence
        self.createdAt = createdAt
    }
}

/// 多模态识别的通用配置；识别结果默认先进入 AI 面板，不自动上屏。
public struct MultimodalConfiguration: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var localeIdentifier: String?
    public var preferOnDeviceRecognition: Bool
    public var showAIpanelAfterRecognition: Bool

    public init(
        enabled: Bool = true,
        localeIdentifier: String? = nil,
        preferOnDeviceRecognition: Bool = true,
        showAIpanelAfterRecognition: Bool = true
    ) {
        self.enabled = enabled
        self.localeIdentifier = localeIdentifier
        self.preferOnDeviceRecognition = preferOnDeviceRecognition
        self.showAIpanelAfterRecognition = showAIpanelAfterRecognition
    }

    public static let `default` = MultimodalConfiguration()
}
