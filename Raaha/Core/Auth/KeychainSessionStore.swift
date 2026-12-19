import Foundation
import Security

enum KeychainSessionStoreError: Error, Equatable {
    case encodingFailed
    case unexpectedStatus(OSStatus)
}

/// Keychain-backed persistent store for Supabase anonymous auth sessions.
/// Never stores sessions in `UserDefaults`, `URLCache`, or unencrypted files.
struct KeychainSessionStore: SupabaseSessionStoring {
    private let service: String
    private let account: String

    init(
        service: String = (Bundle.main.bundleIdentifier ?? "com.teamkahaani.raaha") + ".supabase-auth",
        account: String = "anonymous_session"
    ) {
        self.service = service
        self.account = account
    }

    func loadSession() throws -> SupabaseSession? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecItemNotFound:
            return nil
        case errSecSuccess:
            guard let data = item as? Data else {
                try? clearSession()
                return nil
            }
            let decoder = JSONDecoder()
            if let decoded = try? decoder.decode(SupabaseSession.self, from: data) {
                return decoded
            }
            // Purge corrupted Keychain payload so a fresh session can be established.
            try? clearSession()
            return nil
        default:
            throw KeychainSessionStoreError.unexpectedStatus(status)
        }
    }

    func saveSession(_ session: SupabaseSession) throws {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(session) else {
            throw KeychainSessionStoreError.encodingFailed
        }

        let baseQuery: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]

        let attributesToUpdate: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus != errSecItemNotFound {
            throw KeychainSessionStoreError.unexpectedStatus(updateStatus)
        }

        var addQuery = baseQuery
        addQuery[kSecValueData] = data
        addQuery[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainSessionStoreError.unexpectedStatus(addStatus)
        }
    }

    func clearSession() throws {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            throw KeychainSessionStoreError.unexpectedStatus(status)
        }
    }
}
