import Foundation

/// 效率统计中的提交类别；只记录类别，不记录任何输入正文。
public enum EfficiencyCommitCategory: String, Codable, Sendable, Equatable {
    case plain
    case phrase
    case ai
    case script
    case recognition
}

/// 短语触发词的使用次数。仅保存短的触发词，不保存展开后的正文。
public struct EfficiencyPhraseUsage: Codable, Sendable, Equatable {
    public var keyword: String
    public var count: Int

    public init(keyword: String, count: Int) {
        self.keyword = keyword
        self.count = count
    }
}

/// 按本地日期聚合的一天用量。
public struct EfficiencyDailyUsage: Codable, Sendable, Equatable {
    public var date: String
    public var commitCount: Int
    public var committedCharacters: Int
    public var aiCalls: Int
    public var aiInsertions: Int
    public var estimatedSavedSeconds: Double
    public var recognitionCount: Int
    public var blockedCount: Int

    public init(
        date: String,
        commitCount: Int = 0,
        committedCharacters: Int = 0,
        aiCalls: Int = 0,
        aiInsertions: Int = 0,
        estimatedSavedSeconds: Double = 0,
        recognitionCount: Int = 0,
        blockedCount: Int = 0
    ) {
        self.date = date
        self.commitCount = commitCount
        self.committedCharacters = committedCharacters
        self.aiCalls = aiCalls
        self.aiInsertions = aiInsertions
        self.estimatedSavedSeconds = estimatedSavedSeconds
        self.recognitionCount = recognitionCount
        self.blockedCount = blockedCount
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decodeIfPresent(String.self, forKey: .date) ?? Self.todayKey()
        commitCount = try container.decodeIfPresent(Int.self, forKey: .commitCount) ?? 0
        committedCharacters = try container.decodeIfPresent(Int.self, forKey: .committedCharacters) ?? 0
        aiCalls = try container.decodeIfPresent(Int.self, forKey: .aiCalls) ?? 0
        aiInsertions = try container.decodeIfPresent(Int.self, forKey: .aiInsertions) ?? 0
        estimatedSavedSeconds = try container.decodeIfPresent(Double.self, forKey: .estimatedSavedSeconds) ?? 0
        recognitionCount = try container.decodeIfPresent(Int.self, forKey: .recognitionCount) ?? 0
        blockedCount = try container.decodeIfPresent(Int.self, forKey: .blockedCount) ?? 0
    }

    private static func todayKey() -> String {
        EfficiencyStatsStore.dayKey(Date())
    }
}

/// 效率看板的只读快照，可直接用于双端界面展示。
public struct EfficiencySnapshot: Codable, Sendable, Equatable {
    public var schemaVersion: Int
    public var firstRecordedAt: Date?
    public var lastRecordedAt: Date?
    public var commitCount: Int
    public var committedCharacters: Int
    public var activeInputSeconds: Double
    public var phraseExpansions: Int
    public var aiCalls: Int
    public var aiInsertions: Int
    public var aiFallbackCalls: Int
    public var estimatedSavedSeconds: Double
    public var recognitionCount: Int
    public var blockedCount: Int
    public var topPhrases: [EfficiencyPhraseUsage]
    public var aiCommandCounts: [String: Int]
    public var recognitionSourceCounts: [String: Int]
    public var dailyBuckets: [String: EfficiencyDailyUsage]

    public init(
        schemaVersion: Int = 1,
        firstRecordedAt: Date? = nil,
        lastRecordedAt: Date? = nil,
        commitCount: Int = 0,
        committedCharacters: Int = 0,
        activeInputSeconds: Double = 0,
        phraseExpansions: Int = 0,
        aiCalls: Int = 0,
        aiInsertions: Int = 0,
        aiFallbackCalls: Int = 0,
        estimatedSavedSeconds: Double = 0,
        recognitionCount: Int = 0,
        blockedCount: Int = 0,
        topPhrases: [EfficiencyPhraseUsage] = [],
        aiCommandCounts: [String: Int] = [:],
        recognitionSourceCounts: [String: Int] = [:],
        dailyBuckets: [String: EfficiencyDailyUsage] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.firstRecordedAt = firstRecordedAt
        self.lastRecordedAt = lastRecordedAt
        self.commitCount = commitCount
        self.committedCharacters = committedCharacters
        self.activeInputSeconds = activeInputSeconds
        self.phraseExpansions = phraseExpansions
        self.aiCalls = aiCalls
        self.aiInsertions = aiInsertions
        self.aiFallbackCalls = aiFallbackCalls
        self.estimatedSavedSeconds = estimatedSavedSeconds
        self.recognitionCount = recognitionCount
        self.blockedCount = blockedCount
        self.topPhrases = topPhrases
        self.aiCommandCounts = aiCommandCounts
        self.recognitionSourceCounts = recognitionSourceCounts
        self.dailyBuckets = dailyBuckets
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        firstRecordedAt = try container.decodeIfPresent(Date.self, forKey: .firstRecordedAt)
        lastRecordedAt = try container.decodeIfPresent(Date.self, forKey: .lastRecordedAt)
        commitCount = try container.decodeIfPresent(Int.self, forKey: .commitCount) ?? 0
        committedCharacters = try container.decodeIfPresent(Int.self, forKey: .committedCharacters) ?? 0
        activeInputSeconds = try container.decodeIfPresent(Double.self, forKey: .activeInputSeconds) ?? 0
        phraseExpansions = try container.decodeIfPresent(Int.self, forKey: .phraseExpansions) ?? 0
        aiCalls = try container.decodeIfPresent(Int.self, forKey: .aiCalls) ?? 0
        aiInsertions = try container.decodeIfPresent(Int.self, forKey: .aiInsertions) ?? 0
        aiFallbackCalls = try container.decodeIfPresent(Int.self, forKey: .aiFallbackCalls) ?? 0
        estimatedSavedSeconds = try container.decodeIfPresent(Double.self, forKey: .estimatedSavedSeconds) ?? 0
        recognitionCount = try container.decodeIfPresent(Int.self, forKey: .recognitionCount) ?? 0
        blockedCount = try container.decodeIfPresent(Int.self, forKey: .blockedCount) ?? 0
        topPhrases = try container.decodeIfPresent([EfficiencyPhraseUsage].self, forKey: .topPhrases) ?? []
        aiCommandCounts = try container.decodeIfPresent([String: Int].self, forKey: .aiCommandCounts) ?? [:]
        recognitionSourceCounts = try container.decodeIfPresent([String: Int].self, forKey: .recognitionSourceCounts) ?? [:]
        dailyBuckets = try container.decodeIfPresent([String: EfficiencyDailyUsage].self, forKey: .dailyBuckets) ?? [:]
    }

    /// 依据活跃输入时长估算的字/分钟，不会用跨天的空闲时间拉低速度。
    public var typingCharactersPerMinute: Double {
        guard activeInputSeconds > 0 else { return 0 }
        return Double(committedCharacters) / activeInputSeconds * 60
    }

    public var activeInputMinutes: Double {
        activeInputSeconds / 60
    }

    public var aiSavedMinutes: Double {
        estimatedSavedSeconds / 60
    }

    public func rankedPhrases(limit: Int = 5) -> [EfficiencyPhraseUsage] {
        Array(topPhrases.sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            return $0.keyword < $1.keyword
        }.prefix(max(0, limit)))
    }

    public func todayUsage() -> EfficiencyDailyUsage {
        let key = EfficiencyStatsStore.dayKey(Date())
        return dailyBuckets[key] ?? EfficiencyDailyUsage(date: key)
    }

    /// 双端共用的纯文本报告，避免界面层重复计算指标。
    public func formattedReport() -> String {
        let today = todayUsage()
        let phrases = rankedPhrases()
        var lines: [String] = [
            "今日概览",
            "提交 \(today.commitCount) 次 · 输入 \(today.committedCharacters) 字 · AI \(today.aiCalls) 次",
            "",
            "累计输入",
            "提交 \(commitCount) 次 · 输入 \(committedCharacters) 字",
            "打字速度 \(String(format: "%.1f", typingCharactersPerMinute)) 字/分钟",
            "活跃输入 \(String(format: "%.1f", activeInputMinutes)) 分钟",
            "",
            "AI 效率",
            "调用 \(aiCalls) 次 · 采用 \(aiInsertions) 次 · 本地回退 \(aiFallbackCalls) 次",
            "预计节省 \(String(format: "%.1f", aiSavedMinutes)) 分钟",
            "",
            "输入与隐私",
            "短语展开 \(phraseExpansions) 次 · 语音/OCR \(recognitionCount) 次",
            "敏感场景拦截 \(blockedCount) 次",
            "",
            "TOP 短语"
        ]
        if phrases.isEmpty {
            lines.append("暂无数据")
        } else {
            for (index, phrase) in phrases.enumerated() {
                lines.append("\(index + 1). \(phrase.keyword) · \(phrase.count) 次")
            }
        }
        lines.append("")
        lines.append("统计仅保存在本机，不记录输入正文。")
        return lines.joined(separator: "\n")
    }
}

/// 本地效率统计存储。
///
/// 只写入计数、类别、短触发词和时间；不会写入输入正文、候选内容或 API 密钥。
/// 每次变更前重新读取磁盘，尽量减少输入法、菜单栏、容器 App 多进程同时写入时的丢失。
public actor EfficiencyStatsStore {
    public static let shared = EfficiencyStatsStore()
    public static let defaultFileName = "efficiency-stats.json"

    private let fileURL: URL?
    private let fileManager: FileManager
    private var currentSnapshot: EfficiencySnapshot

    public init(
        directory: URL? = EfficiencyStatsStore.defaultDirectory(),
        fileURL: URL? = nil,
        fileName: String = EfficiencyStatsStore.defaultFileName,
        fileManager: FileManager = .default
    ) {
        let resolvedURL = fileURL ?? directory?.appendingPathComponent(fileName)
        self.fileURL = resolvedURL
        self.fileManager = fileManager
        self.currentSnapshot = EfficiencySnapshot()

        if let resolvedURL,
           let data = try? Data(contentsOf: resolvedURL),
           let decoded = try? JSONDecoder().decode(EfficiencySnapshot.self, from: data) {
            self.currentSnapshot = decoded
        }
    }

    /// macOS 使用共享的 Application Support 目录；iOS 使用 App Group 容器。
    public static func defaultDirectory(fileManager: FileManager = .default) -> URL? {
        if let group = AppGroup.containerURL(fileManager: fileManager) {
            return group
        }
        return fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("InputMethodProduct", isDirectory: true)
    }

    public func snapshot() -> EfficiencySnapshot {
        currentSnapshot
    }

    public func recordCommit(
        characterCount: Int,
        category: EfficiencyCommitCategory,
        phraseKeyword: String? = nil,
        isSensitive: Bool = false
    ) {
        guard characterCount > 0 else { return }
        reloadFromDisk()

        let now = Date()
        touch(now, accumulatesTypingTime: true)
        var day = dayBucket(for: now)

        currentSnapshot.commitCount += 1
        currentSnapshot.committedCharacters += characterCount
        day.commitCount += 1
        day.committedCharacters += characterCount

        if category == .phrase {
            currentSnapshot.phraseExpansions += 1
            if !isSensitive, let keyword = Self.cleanedKeyword(phraseKeyword) {
                if let index = currentSnapshot.topPhrases.firstIndex(where: { $0.keyword == keyword }) {
                    currentSnapshot.topPhrases[index].count += 1
                } else {
                    currentSnapshot.topPhrases.append(EfficiencyPhraseUsage(keyword: keyword, count: 1))
                }
            }
        }

        currentSnapshot.dailyBuckets[day.date] = day
        persist()
    }

    public func recordAIUsage(
        command: String? = nil,
        estimatedSavedSeconds: Double = 30,
        applied: Bool = true,
        usedFallback: Bool = false
    ) {
        reloadFromDisk()

        let now = Date()
        touch(now, accumulatesTypingTime: false)
        var day = dayBucket(for: now)
        let seconds = min(max(estimatedSavedSeconds, 0), 300)

        currentSnapshot.aiCalls += 1
        currentSnapshot.estimatedSavedSeconds += seconds
        day.aiCalls += 1
        day.estimatedSavedSeconds += seconds

        if applied {
            currentSnapshot.aiInsertions += 1
            day.aiInsertions += 1
        }
        if usedFallback {
            currentSnapshot.aiFallbackCalls += 1
        }
        if let command = Self.cleanedKeyword(command), !command.isEmpty {
            currentSnapshot.aiCommandCounts[command, default: 0] += 1
        }

        currentSnapshot.dailyBuckets[day.date] = day
        persist()
    }

    public func recordRecognition(source: RecognitionSource) {
        reloadFromDisk()

        let now = Date()
        touch(now, accumulatesTypingTime: false)
        var day = dayBucket(for: now)

        currentSnapshot.recognitionCount += 1
        currentSnapshot.recognitionSourceCounts[source.rawValue, default: 0] += 1
        day.recognitionCount += 1

        currentSnapshot.dailyBuckets[day.date] = day
        persist()
    }

    public func recordBlocked() {
        reloadFromDisk()

        let now = Date()
        touch(now, accumulatesTypingTime: false)
        var day = dayBucket(for: now)

        currentSnapshot.blockedCount += 1
        day.blockedCount += 1

        currentSnapshot.dailyBuckets[day.date] = day
        persist()
    }

    public func clear() {
        currentSnapshot = EfficiencySnapshot()
        persist()
    }

    // MARK: - Private

    private func touch(_ date: Date, accumulatesTypingTime: Bool) {
        if currentSnapshot.firstRecordedAt == nil {
            currentSnapshot.firstRecordedAt = date
        }
        if accumulatesTypingTime, let last = currentSnapshot.lastRecordedAt {
            let gap = date.timeIntervalSince(last)
            if gap > 0 {
                currentSnapshot.activeInputSeconds += min(gap, 90)
            }
        }
        currentSnapshot.lastRecordedAt = date
    }

    private func dayBucket(for date: Date) -> EfficiencyDailyUsage {
        let key = Self.dayKey(date)
        return currentSnapshot.dailyBuckets[key] ?? EfficiencyDailyUsage(date: key)
    }

    private func reloadFromDisk() {
        guard let fileURL,
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(EfficiencySnapshot.self, from: data) else { return }
        currentSnapshot = decoded
    }

    private func persist() {
        guard let fileURL else { return }
        do {
            try fileManager.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let recent = Array(
                currentSnapshot.dailyBuckets
                    .sorted { $0.key > $1.key }
                    .prefix(30)
            )
            currentSnapshot.dailyBuckets = Dictionary(uniqueKeysWithValues: recent.map { ($0.key, $0.value) })
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(currentSnapshot).write(to: fileURL, options: .atomic)
        } catch {
            // 持久化失败时保留内存态，不影响输入主流程。
        }
    }

    private static func cleanedKeyword(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(40))
    }

    fileprivate static func dayKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
