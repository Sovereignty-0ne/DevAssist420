import Foundation
import Security
import os.log

final class KeychainManager {
    static let shared = KeychainManager()

    static let supportedAPIProviders = ["openai", "anthropic", "xai"]

    private let logger = Logger(subsystem: "com.devassist.app", category: "Keychain")
    private let service = "com.devassist.app"

    private init() {}

    private func account(for provider: String) -> String? {
        let normalized = provider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.supportedAPIProviders.contains(normalized) else { return nil }
        return "api_key.\(normalized)"
    }

    private func credentialQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private func isValidAPIKey(_ key: String, provider: String) -> Bool {
        guard key == key.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty,
              !key.contains("\n"),
              !key.contains("\r") else { return false }

        switch provider {
        case "openai":
            return key.hasPrefix("sk-") && key.count >= 24
        case "anthropic":
            return key.hasPrefix("sk-ant-") && key.count >= 24
        case "xai":
            return key.hasPrefix("xai-") && key.count >= 24
        default:
            return false
        }
    }

    // MARK: - Provider API Key Management

    @discardableResult
    func saveAPIKey(_ key: String, for provider: String) -> Bool {
        let normalized = provider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let account = account(for: normalized),
              isValidAPIKey(key, provider: normalized),
              let data = key.data(using: .utf8) else {
            logger.error("Rejected API credential input for unsupported provider or invalid format")
            return false
        }

        let query = credentialQuery(account: account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        // Update in place first: a failed replacement never deletes the active key.
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            logger.info("Provider API credential updated for \(normalized, privacy: .public)")
            return true
        }
        guard updateStatus == errSecItemNotFound else {
            logger.error("Provider API credential update failed: \(updateStatus)")
            return false
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecSuccess {
            logger.info("Provider API credential added for \(normalized, privacy: .public)")
            return true
        }
        logger.error("Provider API credential add failed: \(addStatus)")
        return false
    }

    func getAPIKey(for provider: String) -> String? {
        guard let account = account(for: provider) else { return nil }
        var query = credentialQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8),
              isValidAPIKey(key, provider: provider.lowercased()) else {
            return nil
        }
        return key
    }

    @discardableResult
    func deleteAPIKey(for provider: String) -> Bool {
        guard let account = account(for: provider) else { return false }
        let status = SecItemDelete(credentialQuery(account: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    func hasAPIKey(for provider: String) -> Bool {
        getAPIKey(for: provider) != nil
    }

    func apiKeyStatus() -> [String: Bool] {
        Dictionary(
            uniqueKeysWithValues: Self.supportedAPIProviders.map { ($0, hasAPIKey(for: $0)) }
        )
    }

    // Backward-compatible OpenAI defaults for existing callers.
    @discardableResult
    func saveAPIKey(_ key: String) -> Bool {
        saveAPIKey(key, for: "openai")
    }

    func getAPIKey() -> String? {
        getAPIKey(for: "openai")
    }

    @discardableResult
    func deleteAPIKey() -> Bool {
        deleteAPIKey(for: "openai")
    }

    // MARK: - OAuth Token Management

    func saveOAuthToken(_ token: String, for provider: String) -> Bool {
        guard let data = token.data(using: .utf8), !token.isEmpty else { return false }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "oauth_\(provider)",
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let updateQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "oauth_\(provider)"
        ]
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(updateQuery as CFDictionary, updateAttributes as CFDictionary)
        if updateStatus == errSecSuccess { return true }
        guard updateStatus == errSecItemNotFound else {
            logger.error("OAuth token update failed for \(provider, privacy: .public): \(updateStatus)")
            return false
        }
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            logger.error("OAuth token add failed for \(provider, privacy: .public): \(status)")
        }
        return status == errSecSuccess
    }

    func getOAuthToken(for provider: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "oauth_\(provider)",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
