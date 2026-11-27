import Foundation

public enum AppGroup {
    public static let identifier = "group.com.example.inputmethod"
    public static let configurationFileName = "input-config.json"

    public static func containerURL(fileManager: FileManager = .default) -> URL? {
        fileManager.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }
}
