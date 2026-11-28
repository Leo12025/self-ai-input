import Foundation

/// 从输入文本与 bundle id 推断当前字段类型；无法判断时返回 nil。
public enum FieldTypeDetector {
    public static func detect(text: String, appIdentifier: String?) -> String? {
        let combined = (text + " " + (appIdentifier ?? "")).lowercased()

        if contains(anyOf: ["password", "passwd", "密码", "pwd"], in: combined) {
            return "password"
        }
        if contains(anyOf: ["otp", "验证码", "verification code", "verify code", "one-time", "sms code"], in: combined) {
            return "verificationCode"
        }
        if contains(anyOf: ["idcard", "id card", "身份证"], in: combined) {
            return "idCard"
        }
        if contains(anyOf: ["bankcard", "bank card", "银行卡", "卡号", "bank"], in: combined) {
            return "bankCard"
        }
        return nil
    }

    /// 将 `detect` 的结果映射为配置里的敏感类别。
    public static func category(forFieldType fieldType: String?) -> SensitiveCategory? {
        guard let fieldType else { return nil }
        switch fieldType.lowercased() {
        case "password", "passwd": return .password
        case "verificationcode", "verification", "otp", "code": return .verificationCode
        case "idcard", "id card": return .idCard
        case "bankcard", "bank card", "bank": return .bankCard
        default: return nil
        }
    }

    private static func contains(anyOf keywords: [String], in text: String) -> Bool {
        keywords.contains { text.contains($0) }
    }
}
