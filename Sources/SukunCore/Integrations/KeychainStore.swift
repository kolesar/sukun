import Foundation
import Security

/// Keychain-persisted OAuth2 token bundle used for Microsoft 365 & Teams Presence.
public struct OAuthTokenBundle: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date
    public var accountDisplayName: String?
    public var accountEmail: String?

    public init(
        accessToken: String,
        refreshToken: String?,
        expiresAt: Date,
        accountDisplayName: String? = nil,
        accountEmail: String? = nil
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.accountDisplayName = accountDisplayName
        self.accountEmail = accountEmail
    }

    public var needsRefresh: Bool {
        Date().addingTimeInterval(240) >= expiresAt
    }
}

public typealias M365TokenBundle = OAuthTokenBundle

public enum KeychainStore {
    public enum AccountSlot: String, Sendable {
        case microsoft365 = "com.sukun.app.m365"

        var accountKey: String { "oauth-token-bundle" }
    }

    public static func saveBundle(_ bundle: OAuthTokenBundle, for slot: AccountSlot) throws {
        try save(bundle, service: slot.rawValue, account: slot.accountKey)
    }

    public static func loadBundle(for slot: AccountSlot) -> OAuthTokenBundle? {
        load(OAuthTokenBundle.self, service: slot.rawValue, account: slot.accountKey)
    }

    public static func clearBundle(for slot: AccountSlot) {
        clear(service: slot.rawValue, account: slot.accountKey)
    }

    // Convenience forwarders preserving existing call sites
    public static func saveTokenBundle(_ bundle: M365TokenBundle) throws {
        try saveBundle(bundle, for: .microsoft365)
    }

    public static func loadTokenBundle() -> M365TokenBundle? {
        loadBundle(for: .microsoft365)
    }

    public static func clearTokenBundle() {
        clearBundle(for: .microsoft365)
    }

    /// Atomically updates an existing Keychain entry in place before falling back to insert,
    /// avoiding token loss if an update fails.
    private static func save<T: Encodable>(_ value: T, service: String, account: String) throws {
        let data = try JSONEncoder().encode(value)

        let matchQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let updateStatus = SecItemUpdate(matchQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus == errSecItemNotFound {
            var addQuery = matchQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
            }
            return
        }

        throw NSError(domain: NSOSStatusErrorDomain, code: Int(updateStatus))
    }

    private static func load<T: Decodable>(_ type: T.Type, service: String, account: String) -> T? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func clear(service: String, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
