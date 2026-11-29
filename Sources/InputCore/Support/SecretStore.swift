import Foundation

#if canImport(Security)
import Security
#endif

public protocol SecretStoring: Sendable {
    func secret(forAccount account: String) -> String?
    func setSecret(_ value: String?, forAccount account: String) -> Bool
}

public struct InMemorySecretStore: SecretStoring {
    /// 引用语义 + 锁，保证 struct 的 Sendable 约束下仍可跨并发域读写。
    private final class Storage: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String: String]

        init(_ values: [String: String]) {
            self.values = values
        }

        func value(for account: String) -> String? {
            lock.lock()
            defer { lock.unlock() }
            return values[account]
        }

        @discardableResult
        func setValue(_ value: String?, for account: String) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if let value, !value.isEmpty {
                values[account] = value
            } else {
                values.removeValue(forKey: account)
            }
            return true
        }
    }

    private let storage: Storage

    public init(_ storage: [String: String] = [:]) {
        self.storage = Storage(storage)
    }

    public func secret(forAccount account: String) -> String? {
        storage.value(for: account)
    }

    @discardableResult
    public func setSecret(_ value: String?, forAccount account: String) -> Bool {
        storage.setValue(value, for: account)
    }
}

public struct KeychainSecretStore: SecretStoring {
    public let service: String
    public let accessGroup: String?

    public init(service: String = "com.leo12025.inputmethod", accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    public func secret(forAccount account: String) -> String? {
        #if canImport(Security)
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
        #else
        return nil
        #endif
    }

    @discardableResult
    public func setSecret(_ value: String?, forAccount account: String) -> Bool {
        #if canImport(Security)
        var base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if let accessGroup {
            base[kSecAttrAccessGroup as String] = accessGroup
        }

        guard let value, !value.isEmpty else {
            return SecItemDelete(base as CFDictionary) == errSecSuccess
                || SecItemDelete(base as CFDictionary) == errSecItemNotFound
        }

        let attributes: [String: Any] = base.merging([
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]) { _, new in new }

        let addStatus = SecItemAdd(attributes as CFDictionary, nil)
        if addStatus == errSecSuccess { return true }
        guard addStatus == errSecDuplicateItem else { return false }

        let updateStatus = SecItemUpdate(
            base as CFDictionary,
            [kSecValueData as String: Data(value.utf8)] as CFDictionary
        )
        return updateStatus == errSecSuccess
        #else
        return false
        #endif
    }
}
