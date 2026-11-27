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

    public init(directory: URL, fileName: String = AppGroup.configurationFileName, fileManager: FileManager = .default) {
        self.fileURL = directory.appendingPathComponent(fileName)
        self.fileManager = fileManager
    }

    public func load() async throws -> InputConfiguration {
        guard fileManager.fileExists(atPath: fileURL.path) else { return .default }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode(InputConfiguration.self, from: data)
    }

    public func save(_ configuration: InputConfiguration) async throws {
        try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(configuration)
        try data.write(to: fileURL, options: .atomic)
    }
}
