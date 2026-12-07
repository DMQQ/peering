import Foundation
import LocalAuthentication
import RemoteCore
import Security

/// Items are bound to the enrolled biometrics and never leave the device: enrolling a new face or finger, or removing the passcode, destroys them.
public struct KeychainMacPasswordBacking: MacPasswordBacking {
    private let service = "pl.dmq.peering.mac-password"

    public init() {}

    public func save(_ secret: Data, account: String) throws {
        try delete(account: account)
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, &error
        ) else {
            throw MacPasswordStoreError.keychain(errSecParam)
        }
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessControl as String: access,
            kSecValueData as String: secret,
        ]
        let status = SecItemAdd(SecretStore.attributes(attributes), nil)
        guard status == errSecSuccess else { throw MacPasswordStoreError.keychain(status) }
    }

    public func read(account: String, reason: String) throws -> Data? {
        let context = LAContext()
        context.localizedReason = reason
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecUseAuthenticationContext as String] = context
        var item: AnyObject?
        let status = SecItemCopyMatching(SecretStore.attributes(query), &item)
        switch status {
        case errSecSuccess: return item as? Data
        case errSecItemNotFound: return nil
        default: throw MacPasswordStoreError.keychain(status)
        }
    }

    /// Asks for attributes only, which needs no authentication, so it never shows a prompt.
    public func contains(account: String) -> Bool {
        var query = baseQuery(account)
        query[kSecReturnAttributes as String] = true
        let context = LAContext()
        context.interactionNotAllowed = true
        query[kSecUseAuthenticationContext as String] = context
        let status = SecItemCopyMatching(SecretStore.attributes(query), nil)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    public func delete(account: String) throws {
        let status = SecItemDelete(SecretStore.attributes(baseQuery(account)))
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw MacPasswordStoreError.keychain(status)
        }
    }

    private func baseQuery(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
