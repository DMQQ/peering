import Foundation
import RemoteCore
import Security
import os

extension StoreManager {
    static let keychainService = "pl.dmq.peering"
    static let keychainAccount = "relayApiKey"

    /// `nil` when the Keychain cannot be read: minting a key then would be a different key on every call, none of them on the paid list.
    func persistedKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: AnyObject?
        let lookup = SecItemCopyMatching(SecretStore.attributes(query), &item)
        if lookup == errSecSuccess,
           let data = item as? Data,
           let key = String(data: data, encoding: .utf8) {
            return key
        }
        if lookup != errSecItemNotFound {
            storeLog.error("the relay key could not be read from the keychain: OSStatus \(lookup, privacy: .public)")
            return nil
        }
        let key = UUID().uuidString
        let attrs: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecValueData as String: Data(key.utf8),
        ]
        let stored = SecItemAdd(SecretStore.attributes(attrs), nil)
        if stored != errSecSuccess {
            storeLog.error("the relay key could not be stored in the keychain: OSStatus \(stored, privacy: .public); the next launch will make another one")
        }
        return key
    }
}
