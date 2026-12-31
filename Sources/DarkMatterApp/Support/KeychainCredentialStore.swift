import Foundation
import Security

enum KeychainCredentialError: LocalizedError {
    case saveFailed(OSStatus)
    case loadFailed(OSStatus)
    case deleteFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .saveFailed(let status): return "Couldn’t save credential to the Keychain (error \(status))."
        case .loadFailed(let status): return "Couldn’t read credential from the Keychain (error \(status))."
        case .deleteFailed(let status): return "Couldn’t remove credential from the Keychain (error \(status))."
        }
    }
}

/// Stores secrets (API keys, access tokens) in the macOS Keychain. Non-secret connection
/// settings belong in UserDefaults; credentials must only ever go through this store.
final class KeychainCredentialStore {
    static let shared = KeychainCredentialStore()

    private let service: String

    init(service: String = "com.darkmatter.app.credentials") {
        self.service = service
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    func save(_ value: String, account: String) throws {
        let data = Data(value.utf8)
        let query = baseQuery(account: account)
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainCredentialError.saveFailed(status) }
    }

    func load(account: String) throws -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainCredentialError.loadFailed(status) }
        guard let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func hasValue(account: String) -> Bool {
        guard let value = try? load(account: account) else { return false }
        return !value.isEmpty
    }

    func delete(account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainCredentialError.deleteFailed(status)
        }
    }
}
