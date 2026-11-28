import Foundation

public struct PrivacyDecision: Equatable, Sendable {
    public let allowed: Bool
    public let blockedCategory: SensitiveCategory?

    public init(allowed: Bool, blockedCategory: SensitiveCategory? = nil) {
        self.allowed = allowed
        self.blockedCategory = blockedCategory
    }
}

public struct PrivacyGuard: Sendable {
    public let configuration: PrivacyConfiguration

    public init(configuration: PrivacyConfiguration = PrivacyConfiguration()) {
        self.configuration = configuration
    }

    /// 带自动检测结果的新重载：显式 fieldType 优先，检测到的类型按配置类别阻断。
    public func canUseCloud(
        text: String,
        fieldType: String?,
        detectedFieldType: String?
    ) -> PrivacyDecision {
        if configuration.sensitiveFieldProtection,
           let detectedFieldType,
           let category = FieldTypeDetector.category(forFieldType: detectedFieldType),
           configuration.blockedCategories.contains(category) {
            return PrivacyDecision(allowed: false, blockedCategory: category)
        }
        return canUseCloud(text: text, fieldType: fieldType ?? detectedFieldType)
    }

    public func canUseCloud(text: String, fieldType: String? = nil) -> PrivacyDecision {
        guard configuration.sensitiveFieldProtection else {
            return PrivacyDecision(allowed: true)
        }

        if let fieldType {
            let lower = fieldType.lowercased()
            if lower.contains("password") || lower.contains("passwd") || lower.contains("密码"),
               configuration.blockedCategories.contains(.password) {
                return PrivacyDecision(allowed: false, blockedCategory: .password)
            }
            if lower.contains("verification") || lower.contains("验证码") || lower.contains("otp"),
               configuration.blockedCategories.contains(.verificationCode) {
                return PrivacyDecision(allowed: false, blockedCategory: .verificationCode)
            }
        }

        if configuration.blockedCategories.contains(.idCard), containsIDCardNumber(in: text) {
            return PrivacyDecision(allowed: false, blockedCategory: .idCard)
        }
        if configuration.blockedCategories.contains(.bankCard), containsBankCardNumber(in: text) {
            return PrivacyDecision(allowed: false, blockedCategory: .bankCard)
        }

        return PrivacyDecision(allowed: true)
    }

    private func containsIDCardNumber(in text: String) -> Bool {
        !matches(pattern: "\\d{17}[0-9Xx]", in: text).isEmpty
    }

    private func containsBankCardNumber(in text: String) -> Bool {
        for candidate in matches(pattern: "\\d{16,19}", in: text) {
            if passesLuhn(candidate) { return true }
        }
        return false
    }

    private func matches(pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsRange = NSRange(location: 0, length: (text as NSString).length)
        return regex.matches(in: text, range: nsRange).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }

    private func passesLuhn(_ digits: String) -> Bool {
        let values = digits.compactMap { $0.wholeNumberValue }
        guard (16...19).contains(values.count) else { return false }

        var sum = 0
        for (index, value) in values.enumerated() {
            var digit = value
            if (values.count - index) % 2 == 0 {
                digit *= 2
                if digit > 9 { digit -= 9 }
            }
            sum += digit
        }
        return sum % 10 == 0
    }
}
