import Foundation

public struct SessionContext: Codable, Sendable, Equatable {
    public var names: [String]
    public var projects: [String]
    public var updatedAt: Date

    public init(names: [String] = [], projects: [String] = [], updatedAt: Date = Date()) {
        self.names = names
        self.projects = projects
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case names, projects, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        names = try container.decodeIfPresent([String].self, forKey: .names) ?? []
        projects = try container.decodeIfPresent([String].self, forKey: .projects) ?? []
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

/// 记住当前会话中出现的姓名/项目，并在提示词前附加稳定前缀。
public actor SessionContextStore {
    private var context: SessionContext

    public init(context: SessionContext = SessionContext()) {
        self.context = context
    }

    public func remember(names: [String] = [], projects: [String] = []) {
        context.names = Self.merging(context.names, with: names)
        context.projects = Self.merging(context.projects, with: projects)
        context.updatedAt = Date()
    }

    public func snapshot() -> SessionContext {
        context
    }

    public func clear() {
        context = SessionContext()
    }

    public func apply(to prompt: String) -> String {
        var parts: [String] = []
        if !context.names.isEmpty {
            parts.append("已知姓名：" + context.names.joined(separator: "、"))
        }
        if !context.projects.isEmpty {
            parts.append("已知项目：" + context.projects.joined(separator: "、"))
        }
        guard !parts.isEmpty else { return prompt }
        return parts.joined(separator: "；") + "。\n" + prompt
    }

    private static func merging(_ existing: [String], with additions: [String]) -> [String] {
        var result = existing
        var seen = Set(existing)
        for rawValue in additions {
            let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, seen.insert(value).inserted else { continue }
            result.append(value)
        }
        return result
    }
}
