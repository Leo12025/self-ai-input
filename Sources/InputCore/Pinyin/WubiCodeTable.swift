import Foundation

/// 五笔码表文本解析器：把常见的纯文本码表转换成可直接注入
/// `PinyinEngine(scheme:wubiDictionary:)` 的 `code → 候选` 字典。
///
/// 支持三种行格式（`code` 为 a-z 编码，必要时自动小写归一化）：
/// - `code<TAB>候选字候选字...`
/// - `code 空格 候选字候选字...`
/// - `code: 候选字候选字...`
///
/// 空行、`#` 注释（含行尾注释）、缺少编码或候选的非法行都会被跳过；
/// 候选按出现顺序去重，UTF-8 BOM 会被忽略。
public struct WubiCodeTable: Sendable {
    private static let separators = CharacterSet.whitespacesAndNewlines.union(
        CharacterSet(charactersIn: ":：")
    )

    public init() {}

    /// 解析内存中的码表文本，返回可直接传给五笔引擎的字典。
    public static func parse(_ text: String) -> [String: [String]] {
        var result: [String: [String]] = [:]

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(rawLine)
            if line.hasPrefix("\u{FEFF}") {
                line.removeFirst()
            }
            if let commentStart = line.firstIndex(of: "#") {
                line = String(line[..<commentStart])
            }
            line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            // 编码只允许 ASCII 字母，且后面必须紧跟分隔符与候选。
            let scalars = Array(line.unicodeScalars)
            var index = 0
            while index < scalars.count {
                let value = scalars[index].value
                if (97...122).contains(value) || (65...90).contains(value) {
                    index += 1
                } else {
                    break
                }
            }
            guard index > 0, index < scalars.count, separators.contains(scalars[index]) else {
                continue
            }

            let code = String(String.UnicodeScalarView(scalars[0..<index])).lowercased()
            let candidateText = String(String.UnicodeScalarView(scalars[(index + 1)...]))
            var values: [String] = []
            var seen = Set<String>()
            for character in candidateText {
                guard !character.unicodeScalars.contains(where: { separators.contains($0) }) else {
                    continue
                }
                let value = String(character)
                if seen.insert(value).inserted {
                    values.append(value)
                }
            }
            guard !values.isEmpty else { continue }

            var merged = result[code] ?? []
            var mergedSeen = Set(merged)
            for value in values where mergedSeen.insert(value).inserted {
                merged.append(value)
            }
            result[code] = merged
        }

        return result
    }

    /// 以 UTF-8 读取码表文件后复用 `parse(_:)`。
    public static func parse(fileURL: URL) throws -> [String: [String]] {
        let text = try String(contentsOf: fileURL, encoding: .utf8)
        return parse(text)
    }
}
