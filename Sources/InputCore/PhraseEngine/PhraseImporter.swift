import Foundation

/// 从常见输入法/片段工具的导出格式中容错导入词条。
public enum PhraseImporter {
    public static func parse(_ text: String, format: PhraseImportFormat) -> [Phrase] {
        // UTF-8 BOM 会被当成首行内容的一部分，统一先剥离。
        let content = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        switch format {
        case .sogou:
            return parseSogou(content)
        case .rime:
            return parseRime(content)
        case .espanso:
            return parseEspanso(content)
        case .raycast:
            return parseRaycast(content)
        }
    }

    // MARK: - Sogou

    private static func parseSogou(_ text: String) -> [Phrase] {
        text.split(whereSeparator: \.isNewline).compactMap { rawLine in
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#"), !line.hasPrefix("//") else { return nil }
            let fields = line.contains("\t")
                ? split(line, delimiter: "\t")
                : split(line, delimiter: ",")
            guard fields.count >= 2, !fields[0].isEmpty, !fields[1].isEmpty else { return nil }
            return Phrase(
                keyword: fields[0],
                expansion: fields[1],
                group: fields.count > 2 && !fields[2].isEmpty ? fields[2] : "导入"
            )
        }
    }

    // MARK: - Rime

    private static func parseRime(_ text: String) -> [Phrase] {
        text.split(whereSeparator: \.isNewline).compactMap { rawLine in
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#"), line != "---" else { return nil }
            let fields = split(line, delimiter: "\t")
            guard fields.count >= 2, !fields[0].isEmpty, !fields[1].isEmpty else { return nil }
            // Rime custom_phrase.txt 格式为 word<TAB>pinyin<TAB>weight。
            return Phrase(keyword: fields[1], expansion: fields[0], group: "rime")
        }
    }

    // MARK: - Espanso

    private static func parseEspanso(_ text: String) -> [Phrase] {
        var phrases: [Phrase] = []
        var trigger: String?
        var replacement: String?
        var blockSeparator: String?
        var blockIndent = 0
        var blockLines: [Substring] = []

        func indentWidth(of line: Substring) -> Int {
            line.prefix(while: { $0 == " " || $0 == "\t" }).count
        }

        func finishBlock() {
            guard let separator = blockSeparator else { return }
            let contentIndent = blockLines
                .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
                .map { indentWidth(of: $0) } ?? blockIndent
            let content = blockLines.map { line -> String in
                guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return "" }
                return String(line.dropFirst(contentIndent))
            }
            replacement = content.joined(separator: separator)
            blockSeparator = nil
            blockLines = []
        }

        func flush() {
            finishBlock()
            guard let trigger, !trigger.isEmpty, let replacement, !replacement.isEmpty else {
                return
            }
            phrases.append(Phrase(keyword: trigger, expansion: replacement, group: "espanso"))
        }

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            let indent = indentWidth(of: rawLine)

            // YAML 块标量：缩进行（含空行）属于上一条 replace，直到遇到新的键或回退缩进。
            if blockSeparator != nil,
               !line.hasPrefix("- trigger:"), !line.hasPrefix("trigger:"), !line.hasPrefix("replace:"),
               line.isEmpty || indent > blockIndent {
                blockLines.append(rawLine)
                continue
            }
            finishBlock()

            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            if line.hasPrefix("- trigger:") || line.hasPrefix("trigger:") {
                flush()
                trigger = unquote(line.split(separator: ":", maxSplits: 1).dropFirst().joined())
                replacement = nil
            } else if line.hasPrefix("replace:") {
                let value = unquote(line.split(separator: ":", maxSplits: 1).dropFirst().joined())
                if ["|", "|-", "|+", ">", ">-", ">+"].contains(value) {
                    blockSeparator = value.hasPrefix("|") ? "\n" : " "
                    blockIndent = indent
                    blockLines = []
                    replacement = nil
                } else {
                    replacement = value
                }
            }
        }
        flush()
        return phrases
    }

    // MARK: - Raycast

    private static func parseRaycast(_ text: String) -> [Phrase] {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else { return [] }

        let items: [[String: Any]]
        if let array = object as? [[String: Any]] {
            items = array
        } else if let wrapper = object as? [String: Any],
                  let snippets = wrapper["snippets"] as? [[String: Any]] {
            items = snippets
        } else {
            return []
        }

        return items.compactMap { item in
            let keyword = item["name"] as? String
                ?? item["snippet"] as? String
                ?? item["trigger"] as? String
            let expansion = item["text"] as? String
                ?? item["content"] as? String
                ?? item["replace"] as? String
            guard let keyword, let expansion, !keyword.isEmpty, !expansion.isEmpty else { return nil }
            return Phrase(keyword: keyword, expansion: expansion, group: "raycast")
        }
    }

    // MARK: - Helpers

    private static func split(_ line: String, delimiter: Character) -> [String] {
        var fields: [String] = []
        var current = ""
        var quoted = false
        for character in line {
            if character == "\"" {
                quoted.toggle()
            } else if character == delimiter && !quoted {
                fields.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                current = ""
            } else {
                current.append(character)
            }
        }
        fields.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
        return fields
    }

    private static func unquote(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return trimmed }
        if (trimmed.hasPrefix("\"") && trimmed.hasSuffix("\""))
            || (trimmed.hasPrefix("'") && trimmed.hasSuffix("'")) {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }
}
