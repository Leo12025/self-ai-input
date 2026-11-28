import Foundation

/// 记录用户选词，并按“次数 + 时间衰减”计算稳定的个人词频。
/// 数据以 JSON 形式持久化到注入的目录或文件 URL，核心层不依赖宿主 App 的沙盒路径。
public actor UserDictionaryStore {
    private struct SelectionRecord: Codable, Sendable {
        var count: Int
        var lastSeen: TimeInterval
    }

    public static let defaultFileName = "user-dictionary.json"

    private let fileURL: URL?
    private let fileManager: FileManager
    private var records: [String: [String: SelectionRecord]]

    public init(
        directory: URL? = nil,
        fileURL: URL? = nil,
        fileName: String = UserDictionaryStore.defaultFileName,
        fileManager: FileManager = .default
    ) {
        let resolvedURL = fileURL ?? directory?.appendingPathComponent(fileName)
        self.fileURL = resolvedURL
        self.fileManager = fileManager
        self.records = [:]

        if let resolvedURL,
           let data = try? Data(contentsOf: resolvedURL),
           let decoded = try? JSONDecoder().decode([String: [String: SelectionRecord]].self, from: data) {
            self.records = decoded
        }
    }

    /// 选词一次；重复选择会提高次数并刷新最近使用时间。
    public func recordSelection(pinyin: String, candidate: String) {
        let key = Self.normalize(pinyin)
        let value = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !value.isEmpty else { return }

        var bucket = records[key] ?? [:]
        var record = bucket[value] ?? SelectionRecord(count: 0, lastSeen: 0)
        record.count += 1
        record.lastSeen = Date().timeIntervalSince1970
        bucket[value] = record
        records[key] = bucket
        persist()
    }

    /// 按个人权重从高到低返回候选（同分按字符串顺序，保证确定性）。
    public func candidates(for pinyin: String) -> [String] {
        let key = Self.normalize(pinyin)
        guard let bucket = records[key] else { return [] }
        let now = Date().timeIntervalSince1970
        return bucket.keys.sorted { lhs, rhs in
            let lhsScore = Self.score(of: bucket[lhs]!, now: now)
            let rhsScore = Self.score(of: bucket[rhs]!, now: now)
            if lhsScore != rhsScore { return lhsScore > rhsScore }
            return lhs < rhs
        }
    }

    /// 归一化个人词频，范围 (0, 1]；未学习过返回 0。
    public func personalFrequency(for pinyin: String, candidate: String) -> Double {
        let key = Self.normalize(pinyin)
        guard let bucket = records[key], let record = bucket[candidate] else { return 0 }
        let now = Date().timeIntervalSince1970
        let total = bucket.values.reduce(0) { $0 + Self.score(of: $1, now: now) }
        guard total > 0 else { return 0 }
        return Self.score(of: record, now: now) / total
    }

    /// 供 `PinyinEngine` 重排候选使用的词频表。
    public func frequencyMap(for pinyin: String) -> [String: Double] {
        let key = Self.normalize(pinyin)
        guard let bucket = records[key] else { return [:] }
        var result: [String: Double] = [:]
        for (candidate, _) in bucket {
            result[candidate] = personalFrequency(for: key, candidate: candidate)
        }
        return result
    }

    public func clear() {
        records.removeAll()
        guard let fileURL else { return }
        try? fileManager.removeItem(at: fileURL)
    }

    // MARK: - Private

    private func persist() {
        guard let fileURL else { return }
        do {
            try fileManager.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(records).write(to: fileURL, options: .atomic)
        } catch {
            // 持久化失败时保留内存态，不向调用方抛错。
        }
    }

    private static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// 次数为主，最近使用提供额外权重；一天内最新选择约等于额外一次计数。
    private static func score(of record: SelectionRecord, now: TimeInterval) -> Double {
        let age = max(0, now - record.lastSeen)
        let recency = 1.0 / (1.0 + age / 86_400)
        return Double(record.count) + recency
    }
}
