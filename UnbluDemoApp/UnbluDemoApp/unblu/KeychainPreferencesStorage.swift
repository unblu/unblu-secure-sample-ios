import Foundation
import Security
import UnbluCoreSDK

/// Keychain-backed `UnbluPreferencesStorage` (MASVS-STORAGE-1): the SDK's UserDefaults default writes a
/// plaintext plist, and its own Keychain storage is deprecated — apps must supply their own (README Step 6).
/// AfterFirstUnlockThisDeviceOnly keeps values encrypted until first unlock and out of backups.
final class KeychainPreferencesStorage: UnbluPreferencesStorage {

    private let service = "com.unblu.demoapp.preferences"

    private func baseQuery(for key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }

    func put(key: String, value: String?) {
        var query = baseQuery(for: key)
        SecItemDelete(query as CFDictionary)
        guard let value = value, let data = value.data(using: .utf8) else { return }
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            print("[KeychainPreferencesStorage] Failed to store '\(key)' (OSStatus \(status))")
        }
    }

    func get(key: String) -> String? {
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
