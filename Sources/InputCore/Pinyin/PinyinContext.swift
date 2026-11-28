import Foundation

/// 拼音候选重排所需的上下文；两个字段都可为空。
public struct PinyinContext: Sendable, Equatable {
    public var precedingText: String?
    public var appIdentifier: String?

    public init(precedingText: String? = nil, appIdentifier: String? = nil) {
        self.precedingText = precedingText
        self.appIdentifier = appIdentifier
    }
}
