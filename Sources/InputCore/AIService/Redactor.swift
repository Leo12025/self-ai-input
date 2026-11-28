import Foundation

/// 发送前对常见敏感标识做确定性脱敏，短文本保持可读。
public enum Redactor {
    public static func redact(_ text: String) -> String {
        let patterns = [
            "[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}",
            "(?<![0-9])[0-9]{17}[0-9Xx](?![0-9A-Za-z])",
            "(?<![0-9])[0-9]{16,19}(?![0-9])",
            "(?<![0-9])1[3-9][0-9]{9}(?![0-9])"
        ]
        var result = text
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(location: 0, length: (result as NSString).length)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "[已脱敏]")
        }
        return result
    }
}
