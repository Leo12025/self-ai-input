import Foundation

/// 全拼候选引擎：内置词库、音节切分、声调/ü 归一化以及词语优先级排序。
public struct PinyinEngine: Sendable {
    public struct Options: Sendable {
        /// 最终返回的候选数量上限。
        public var maximumCandidates: Int
        /// 组合候选搜索时每一层保留的状态数。
        public var compositionBeamWidth: Int
        /// 每个音节或词片段参与组合的候选数。
        public var candidatesPerChunk: Int
        /// 无精确匹配时是否尝试 zh/z、ch/c、ing/in 等常见模糊音。
        public var fuzzyMatching: Bool

        public init(
            maximumCandidates: Int = 40,
            compositionBeamWidth: Int = 24,
            candidatesPerChunk: Int = 8,
            fuzzyMatching: Bool = true
        ) {
            self.maximumCandidates = max(1, maximumCandidates)
            self.compositionBeamWidth = max(1, compositionBeamWidth)
            self.candidatesPerChunk = max(1, candidatesPerChunk)
            self.fuzzyMatching = fuzzyMatching
        }
    }

    private let dictionary: PinyinDictionary
    private let scheme: InputScheme
    private let wubiDictionary: [String: [String]]
    private let options: Options

    /// 使用内置 Rime 词库创建引擎；默认全拼，旧调用方无需修改。
    public init(options: Options = Options(), scheme: InputScheme = .pinyin) {
        self.dictionary = .bundled
        self.scheme = scheme
        self.wubiDictionary = Self.mergedWubiDictionary([:])
        self.options = options
    }

    /// 使用自定义拼音表创建引擎，便于宿主 App 覆盖或测试。
    public init(
        dictionary: [String: [String]],
        options: Options = Options(),
        scheme: InputScheme = .pinyin
    ) {
        self.dictionary = PinyinDictionary(entries: dictionary)
        self.scheme = scheme
        self.wubiDictionary = Self.mergedWubiDictionary([:])
        self.options = options
    }

    /// 五笔方案：注入 code → 候选表，与内置常用码表合并（注入项优先）。
    public init(
        scheme: InputScheme,
        wubiDictionary: [String: [String]],
        options: Options = Options()
    ) {
        self.dictionary = .bundled
        self.scheme = scheme
        self.wubiDictionary = Self.mergedWubiDictionary(wubiDictionary)
        self.options = options
    }

    /// 返回输入缓冲区对应的中文候选，已按常用度排序并去重。
    public func candidates(for buffer: String) -> [String] {
        switch scheme {
        case .pinyin:
            return candidates(forNormalized: Self.normalize(buffer))
        case .shuangpin:
            guard let decoded = Self.decodeShuangpin(buffer) else { return [] }
            return candidates(forNormalized: Self.normalize(decoded))
        case .wubi:
            return candidates(forWubi: buffer)
        }
    }

    private func candidates(forNormalized normalized: String) -> [String] {
        guard !normalized.isEmpty else { return [] }

        var results: [String] = []
        var seen = Set<String>()

        func append(_ text: String) {
            guard seen.insert(text).inserted, results.count < options.maximumCandidates else { return }
            results.append(text)
        }

        for entry in dictionary.entries[normalized] ?? [] {
            append(entry.text)
        }

        let paths = segmentations(of: normalized)
        for path in paths {
            for composition in compositions(for: path) {
                append(composition)
            }
        }

        if results.isEmpty && options.fuzzyMatching {
            for key in Self.fuzzyVariants(of: normalized) {
                for entry in dictionary.entries[key] ?? [] {
                    append(entry.text)
                }
            }
        }

        return results
    }

    // MARK: - Input schemes

    /// 微软拼音风格双拼补全版：首键为声母，第二键为韵母；zh/ch/sh 对应 v/i/u，
    /// 零声母用 o 占位，ing 用 `;`。韵母键位以微软双拼完整键位图为准：
    /// a, o(o/uo), e, i, u, y(uai/ü), l(ai), z(ei), k(ao), b(ou),
    /// j(an), f(en), h(ang), g(eng), r(uan/üan/er), m(ian), d(iang/uang),
    /// ;(ing), s(ong/iong), x(ie), c(iao), t(ue/üe), p(un/ün), q(iu), w(ua/ia),
    /// v(ui), n(in)。另在 u/i 键补 ui、f 键补 in 作为兼容写法，单韵母始终排在前面。
    /// 一音多键位（如 uang/iang、u/ui、en/in）按内置音节表选择合法读音；
    /// 无法组成完整音节时返回空，不会让后列韵母覆盖单韵母的既有读音。
    private static let shuangpinInitials: [Character: String] = [
        "b": "b", "p": "p", "m": "m", "f": "f", "d": "d", "t": "t",
        "n": "n", "l": "l", "g": "g", "k": "k", "h": "h", "j": "j",
        "q": "q", "x": "x", "v": "zh", "i": "ch", "u": "sh",
        "r": "r", "z": "z", "c": "c", "s": "s", "y": "y", "w": "w",
        "o": ""
    ]

    private static let shuangpinFinals: [Character: [String]] = [
        "a": ["a"], "o": ["o", "uo"], "e": ["e"], "i": ["i", "ui"], "u": ["u", "ui"],
        "y": ["uai", "ü"], "l": ["ai"], "z": ["ei"], "k": ["ao"], "b": ["ou"],
        "j": ["an"], "f": ["en", "in"], "h": ["ang"], "g": ["eng"],
        "r": ["uan", "üan", "er"], "m": ["ian"], "d": ["iang", "uang"],
        ";": ["ing"], "s": ["ong", "iong"], "x": ["ie"], "c": ["iao"],
        "t": ["ue", "üe"], "p": ["un", "ün"], "q": ["iu"], "w": ["ua", "ia"],
        "v": ["ui"], "n": ["in"]
    ]

    private static func decodeShuangpin(_ buffer: String) -> String? {
        var tokens: [Character] = []
        for scalar in buffer.lowercased().unicodeScalars {
            if (97...122).contains(scalar.value) || scalar.value == 59 {
                tokens.append(Character(scalar))
            }
        }
        guard !tokens.isEmpty, tokens.count % 2 == 0 else { return nil }

        var syllables: [String] = []
        var index = 0
        while index < tokens.count {
            guard let initial = shuangpinInitials[tokens[index]],
                  let candidates = shuangpinFinals[tokens[index + 1]] else { return nil }
            let resolved = candidates
                .map { shuangpinFinal($0, after: initial) }
                .map { initial + $0 }
                .first { PinyinDictionaryData.syllables.contains($0) }
            guard let syllable = resolved else { return nil }
            syllables.append(syllable)
            index += 2
        }
        return syllables.joined()
    }

    private static func shuangpinFinal(_ final: String, after initial: String) -> String {
        let usesV = initial == "n" || initial == "l"
        switch final {
        case "ü": return usesV ? "v" : "u"
        case "üe", "ue": return usesV ? "ve" : "ue"
        case "üan": return usesV ? "van" : "uan"
        case "ün": return usesV ? "vn" : "un"
        default: return final
        }
    }

    /// 五笔 86 内置常用字表：25 个一级简码、常见二级简码、键名全码与高频字，
    /// 仍是常用字集而非完整 86 码表；需要完整覆盖时用
    /// `init(scheme:wubiDictionary:)` 注入或替换码表（注入项优先）。
    private static let builtInWubiDictionary: [String: [String]] = [
        // 一级简码
        "g": ["一"], "f": ["地"], "d": ["在"], "s": ["要"], "a": ["工"],
        "h": ["上"], "j": ["是"], "k": ["中"], "l": ["国"], "m": ["同"],
        "t": ["和"], "r": ["的"], "e": ["有"], "w": ["人"], "q": ["我"],
        "y": ["主"], "u": ["产"], "i": ["不"], "o": ["为"], "p": ["这"],
        "n": ["民"], "b": ["了"], "v": ["发"], "c": ["以"], "x": ["经"],

        // 二级简码与常见多码
        "gg": ["五"], "dd": ["大"], "ss": ["林"], "jj": ["日"], "kk": ["口"],
        "ll": ["田"], "mm": ["山"], "ee": ["月"], "ww": ["从"], "qq": ["金"],
        "vv": ["女"], "yy": ["文"], "vb": ["好"], "wqi": ["你"],

        // 键名/成字字根全码（86）
        "gggg": ["王"], "ffff": ["土"], "dddd": ["大"], "ssss": ["木"], "aaaa": ["工"],
        "hhhh": ["目"], "jjjj": ["日"], "kkkk": ["口"], "llll": ["田"], "mmmm": ["山"],
        "tttt": ["禾"], "rrrr": ["白"], "eeee": ["月"], "wwww": ["人"], "qqqq": ["金"],
        "yyyy": ["言"], "uuuu": ["立"], "iiii": ["水"], "oooo": ["火"], "pppp": ["之"],
        "nnnn": ["已"], "bbbb": ["子"], "vvvv": ["女"], "cccc": ["又"],

        // 高频字全码/简码（86）
        "gdi": ["天"], "ghi": ["下"], "ihty": ["小"], "goi": ["来"], "fcu": ["去"],
        "wfcu": ["会"], "rhfk": ["年"], "jfy": ["时"], "yukq": ["说"], "rhf": ["看"],
        "shnu": ["想"], "wdty": ["做"], "fbn": ["地"], "dhfd": ["在"], "def": ["有"],
        "jghu": ["是"], "khk": ["中"], "lgyi": ["国"], "mgkd": ["同"], "tkg": ["和"],
        "rqyy": ["的"], "trnt": ["我"], "ylyi": ["为"], "ypi": ["这"], "nav": ["民"],
        "bnh": ["了"], "nywy": ["以"], "gii": ["不"], "svf": ["要"]
    ]

    private static func mergedWubiDictionary(_ injected: [String: [String]]) -> [String: [String]] {
        var result = builtInWubiDictionary
        for (rawKey, values) in injected {
            let key = normalize(rawKey)
            guard !key.isEmpty else { continue }
            var unique: [String] = []
            var seen = Set<String>()
            for value in values where seen.insert(value).inserted {
                unique.append(value)
            }
            guard !unique.isEmpty else { continue }
            result[key] = unique + (result[key] ?? []).filter { !seen.contains($0) }
        }
        return result
    }

    private func candidates(forWubi buffer: String) -> [String] {
        let code = Self.normalize(buffer)
        guard !code.isEmpty else { return [] }

        var results: [String] = []
        var seen = Set<String>()
        func append(_ values: [String]) {
            for value in values where seen.insert(value).inserted {
                guard results.count < options.maximumCandidates else { return }
                results.append(value)
            }
        }

        if let exact = wubiDictionary[code] { append(exact) }
        // 输入尚未打完多码时按码长补齐候选；一级简码仍需精确输入单码。
        if code.count >= 2 {
            let longer = wubiDictionary.keys
                .filter { $0.count > code.count && $0.hasPrefix(code) }
                .sorted { $0.count < $1.count }
            for key in longer { append(wubiDictionary[key] ?? []) }
        }
        return results
    }

    // MARK: - Normalization

    /// 去掉声调、空格和分隔符，统一 ü / v / u: 写法。
    fileprivate static func normalize(_ value: String) -> String {
        var text = value.lowercased()
        let replacements = [
            "ü": "v", "ǖ": "v", "ǘ": "v", "ǚ": "v", "ǜ": "v",
            "u:": "v", "v:": "v", "'": "", "’": "", "-": ""
        ]
        for (source, target) in replacements {
            text = text.replacingOccurrences(of: source, with: target)
        }
        text = text.folding(options: [.diacriticInsensitive], locale: nil)

        var normalized = ""
        for scalar in text.unicodeScalars where (97...122).contains(scalar.value) {
            normalized.unicodeScalars.append(scalar)
        }
        return normalized
    }

    private static func fuzzyVariants(of key: String) -> [String] {
        var variants = [key]
        let replacements = [
            ("zh", "z"), ("ch", "c"), ("sh", "s"),
            ("ing", "in"), ("eng", "en"), ("ang", "an")
        ]
        for (source, target) in replacements {
            let current = variants
            for variant in current where variant.contains(source) {
                let replaced = variant.replacingOccurrences(of: source, with: target)
                if replaced != variant, !variants.contains(replaced) {
                    variants.append(replaced)
                    if variants.count >= 16 { break }
                }
            }
            if variants.count >= 16 { break }
        }
        return Array(variants.dropFirst().prefix(12))
    }

    // MARK: - Segmentation

    /// 将连续拼音切成合法音节，优先段数少的切法。
    private func segmentations(of input: String) -> [[String]] {
        let characters = Array(input)
        var results: [[String]] = []

        func walk(_ index: Int, _ path: [String]) {
            guard results.count < 64 else { return }
            if index == characters.count {
                results.append(path)
                return
            }
            let remaining = characters.count - index
            for length in stride(from: min(dictionary.maxSyllableLength, remaining), through: 1, by: -1) {
                let syllable = String(characters[index..<(index + length)])
                guard dictionary.syllables.contains(syllable) else { continue }
                walk(index + length, path + [syllable])
                guard results.count < 64 else { return }
            }
        }

        walk(0, [])
        return results
            .enumerated()
            .sorted { lhs, rhs in
                if lhs.element.count != rhs.element.count {
                    return lhs.element.count < rhs.element.count
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private struct CompositionState {
        let text: String
        let score: Double
        let index: Int
    }

    /// 以音节序列为单元，用 beam search 组合单字和词候选。
    private func compositions(for syllables: [String]) -> [String] {
        var states = [CompositionState(text: "", score: 0, index: 0)]
        var seen = Array(repeating: Set<String>(), count: syllables.count + 1)
        seen[0].insert("")

        var completed: [CompositionState] = []
        var completedTexts = Set<String>()

        while !states.isEmpty {
            var next: [CompositionState] = []
            for state in states {
                if state.index == syllables.count {
                    if completedTexts.insert(state.text).inserted {
                        completed.append(state)
                    }
                    continue
                }
                let maxLength = min(4, syllables.count - state.index)
                for length in 1...maxLength {
                    let end = state.index + length
                    let key = syllables[state.index..<end].joined()
                    guard let entries = dictionary.entries[key], !entries.isEmpty else { continue }
                    let phraseBonus = length > 1 ? Double(length - 1) * 12 : 0

                    for (rank, entry) in entries.prefix(options.candidatesPerChunk).enumerated() {
                        let text = state.text + entry.text
                        guard seen[end].insert(text).inserted else { continue }
                        let score = state.score
                            + Double(max(0, options.candidatesPerChunk * 2 - rank))
                            + phraseBonus
                        next.append(CompositionState(text: text, score: score, index: end))
                    }
                }
            }
            if next.isEmpty { break }
            next.sort { $0.score > $1.score }
            states = Array(next.prefix(options.compositionBeamWidth))
        }

        return completed
            .sorted { $0.score > $1.score }
            .prefix(options.maximumCandidates)
            .map(\.text)
    }

    // MARK: - Compatibility

    /// 旧版轻量词表，保留给显式传入自定义字典的调用方。
    public static let defaultDictionary: [String: [String]] = [
        "a": ["啊", "阿"],
        "wo": ["我", "窝"],
        "ni": ["你", "尼", "泥"],
        "hao": ["好", "号", "豪"],
        "ma": ["吗", "马", "妈"],
        "shi": ["是", "事", "时", "诗"],
        "de": ["的", "得", "地"],
        "le": ["了", "乐"],
        "zai": ["在", "再", "载"],
        "xie": ["谢", "写", "些"],
        "nihao": ["你好"],
        "xiexie": ["谢谢"],
        "zaijian": ["再见"],
        "zhongwen": ["中文"],
        "shuru": ["输入"],
        "fanyi": ["翻译"],
        "runse": ["润色"],
        "chenggong": ["成功"],
        "kaishi": ["开始"],
        "jieshu": ["结束"]
    ]
}

private struct PinyinEntry: Hashable, Sendable {
    let text: String
    let weight: Int
}

private struct PinyinDictionary: Sendable {
    let entries: [String: [PinyinEntry]]
    let syllables: Set<String>
    let maxSyllableLength: Int

    static let bundled = PinyinDictionary()

    private init() {
        var entries: [String: [PinyinEntry]] = [:]
        for line in PinyinDictionaryData.payload.split(separator: "\n", omittingEmptySubsequences: true) {
            let columns = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            guard columns.count == 2 else { continue }
            let key = String(columns[0])
            var candidates: [PinyinEntry] = []
            for field in columns[1].split(separator: ",", omittingEmptySubsequences: true) {
                let pair = field.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
                guard pair.count == 2, let weight = Int(pair[1]) else { continue }
                candidates.append(PinyinEntry(text: String(pair[0]), weight: weight))
            }
            entries[key] = candidates
        }
        self.entries = entries
        self.syllables = PinyinDictionaryData.syllables
        self.maxSyllableLength = self.syllables.map(\.count).max() ?? 6
    }

    init(entries: [String: [String]]) {
        var converted: [String: [PinyinEntry]] = [:]
        for (key, values) in entries {
            let normalizedKey = PinyinEngine.normalize(key)
            guard !normalizedKey.isEmpty else { continue }
            converted[normalizedKey] = values.enumerated().map { index, text in
                PinyinEntry(text: text, weight: max(0, values.count - index))
            }
        }
        let syllableKeys = Set(
            converted.keys.filter { key in
                key.count <= 6 && key.unicodeScalars.allSatisfy { (97...122).contains($0.value) }
            }
        )
        self.entries = converted
        self.syllables = syllableKeys.isEmpty ? Set(converted.keys) : syllableKeys
        self.maxSyllableLength = self.syllables.map(\.count).max() ?? 6
    }
}

public extension PinyinEngine {
    /// 在基础候选之上，用个人词频与上下文做确定性重排，并保持候选数量上限。
    func candidates(
        for buffer: String,
        context: PinyinContext,
        userDictionary: [String: Double]? = nil
    ) -> [String] {
        let base = candidates(for: buffer)
        guard !base.isEmpty else { return [] }

        let preceding = context.precedingText ?? ""
        let textTokens = Self.contextTokens(in: preceding, separator: .whitespacesAndNewlines.union(.punctuationCharacters))
        let appTokens = Self.contextTokens(in: context.appIdentifier ?? "", separator: CharacterSet.alphanumerics.inverted)
        let personalWeight = Double(max(10, base.count * 2))

        let ranked = base.enumerated().map { index, candidate -> (text: String, index: Int, score: Double) in
            let rankScore = Double(base.count - index)
            let frequencyScore = (userDictionary?[candidate] ?? 0) * personalWeight
            var contextScore = 0.0
            if !preceding.isEmpty {
                if preceding.contains(candidate) { contextScore += 6 }
                if textTokens.contains(where: { $0.contains(candidate) }) { contextScore += 3 }
            }
            if appTokens.contains(where: { $0.caseInsensitiveCompare(candidate) == .orderedSame }) {
                contextScore += 2
            }
            return (candidate, index, rankScore + frequencyScore + contextScore)
        }

        let ordered = ranked.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.index < rhs.index
        }
        return Array(ordered.prefix(options.maximumCandidates).map(\.text))
    }

    private static func contextTokens(in text: String, separator: CharacterSet) -> [String] {
        guard !text.isEmpty else { return [] }
        return text.components(separatedBy: separator).filter { !$0.isEmpty }
    }
}
