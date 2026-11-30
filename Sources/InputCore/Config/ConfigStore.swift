import Foundation

public protocol ConfigStore: Sendable {
    func load() async throws -> InputConfiguration
    func save(_ configuration: InputConfiguration) async throws
}

public actor InMemoryConfigStore: ConfigStore {
    private var configuration: InputConfiguration

    public init(configuration: InputConfiguration = .default) {
        self.configuration = configuration
    }

    public func load() async throws -> InputConfiguration {
        configuration
    }

    public func save(_ configuration: InputConfiguration) async throws {
        self.configuration = configuration
    }
}

public actor FileConfigStore: ConfigStore {
    private let fileURL: URL
    private let fileManager: FileManager
    /// 本进程最近一次读到的配置，用于识别这次 save 实际改动了哪些顶层字段。
    private var baseline: InputConfiguration?

    public init(directory: URL, fileName: String = AppGroup.configurationFileName, fileManager: FileManager = .default) {
        self.fileURL = directory.appendingPathComponent(fileName)
        self.fileManager = fileManager
    }

    public func load() async throws -> InputConfiguration {
        let configuration = try readConfiguration()
        baseline = configuration
        return configuration
    }

    /// 读-合并-写：只把相对 baseline 改动的顶层字段写回当前磁盘内容，
    /// 避免两个进程并发保存不同字段时互相覆盖。
    public func save(_ configuration: InputConfiguration) async throws {
        let base = try baseline ?? readConfiguration()
        let current = try readConfiguration()
        let merged = Self.merge(base: base, incoming: configuration, current: current)
        try writeConfiguration(merged)
        baseline = merged
    }

    private func readConfiguration() throws -> InputConfiguration {
        guard fileManager.fileExists(atPath: fileURL.path) else { return .default }
        let data: Data
        #if canImport(Darwin)
        var coordinationError: NSError?
        var readError: Error?
        var coordinatedData: Data?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: fileURL,
            options: [],
            error: &coordinationError
        ) { url in
            do { coordinatedData = try Data(contentsOf: url) } catch { readError = error }
        }
        if let coordinationError { throw coordinationError }
        if let readError { throw readError }
        guard let coordinatedData else { return .default }
        data = coordinatedData
        #else
        data = try Data(contentsOf: fileURL)
        #endif
        return try JSONDecoder().decode(InputConfiguration.self, from: data)
    }

    private func writeConfiguration(_ configuration: InputConfiguration) throws {
        try fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(configuration)
        #if canImport(Darwin)
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(
            writingItemAt: fileURL,
            options: [.forReplacing],
            error: &coordinationError
        ) { url in
            do { try data.write(to: url, options: .atomic) } catch { writeError = error }
        }
        if let coordinationError { throw coordinationError }
        if let writeError { throw writeError }
        #else
        try data.write(to: fileURL, options: .atomic)
        #endif
    }

    private static func merge(
        base: InputConfiguration,
        incoming: InputConfiguration,
        current: InputConfiguration
    ) -> InputConfiguration {
        var result = current
        func apply<T: Equatable>(_ keyPath: WritableKeyPath<InputConfiguration, T>) {
            if incoming[keyPath: keyPath] != base[keyPath: keyPath] {
                result[keyPath: keyPath] = incoming[keyPath: keyPath]
            }
        }
        apply(\.schemaVersion)
        apply(\.phrases)
        apply(\.hotkeys)
        apply(\.gesture)
        apply(\.ai)
        apply(\.privacy)
        apply(\.sceneProfiles)
        apply(\.phrasePrefix)
        apply(\.customVariables)
        apply(\.scripts)
        apply(\.cloudDictionary)
        apply(\.userDictionary)
        apply(\.multimodal)
        apply(\.inputScheme)
        return result
    }
}
