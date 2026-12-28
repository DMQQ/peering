import Foundation
import Security
import os

/// The Keychain as a ``PinBacking``: one generic password per slot.
///
/// The two layouts are the ones installed builds already hold, down to the backup's account name. Changing a field of either strands every pairing made with that build.
struct KeychainPinBacking: PinBacking {
    enum Accessibility: Sendable {
        case afterFirstUnlock
        /// A backup restored onto another device must not bring this one's trust along.
        case afterFirstUnlockThisDeviceOnly

        var attribute: CFString {
            switch self {
            case .afterFirstUnlock: kSecAttrAccessibleAfterFirstUnlock
            case .afterFirstUnlockThisDeviceOnly: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            }
        }
    }

    let service: String
    let account: String
    let backupAccount: String
    /// Never `WhenUnlocked`: a Mac accepts connections at login with nobody present.
    let accessibility: Accessibility
    /// Whether a write to an item that exists states the accessibility again. The Mac's layout always has; the phone's never did.
    let restatesAccessibilityOnUpdate: Bool

    /// Where every shipped Mac host keeps its phones.
    static let hostStandard = pairedPhones(service: "pl.dmq.peering.pins", account: "paired-clients")
    /// Where every shipped phone keeps its Macs.
    static let phoneStandard = pairedMacs(service: "pl.dmq.peering.client.pins", account: "paired-hosts")

    /// The Mac's store of the phones it trusts.
    static func pairedPhones(service: String, account: String) -> KeychainPinBacking {
        KeychainPinBacking(
            service: service,
            account: account,
            backupAccount: account + "-backup",
            accessibility: .afterFirstUnlockThisDeviceOnly,
            restatesAccessibilityOnUpdate: true
        )
    }

    /// The phone's store of the Macs it trusts.
    static func pairedMacs(service: String, account: String) -> KeychainPinBacking {
        #if os(iOS)
        let accessibility = Accessibility.afterFirstUnlockThisDeviceOnly
        #else
        let accessibility = Accessibility.afterFirstUnlock
        #endif
        return KeychainPinBacking(
            service: service,
            account: account,
            backupAccount: account + ".backup",
            accessibility: accessibility,
            restatesAccessibilityOnUpdate: false
        )
    }

    func item(_ slot: PinSlot) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: slot == .primary ? account : backupAccount,
        ]
    }

    func updateAttributes(_ data: Data) -> [String: Any] {
        var attributes: [String: Any] = [kSecValueData as String: data]
        if restatesAccessibilityOnUpdate { attributes[kSecAttrAccessible as String] = accessibility.attribute }
        return attributes
    }

    func insertAttributes(_ data: Data, into slot: PinSlot) -> [String: Any] {
        var attributes = item(slot)
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = accessibility.attribute
        return attributes
    }

    func read(_ slot: PinSlot) -> PinRead {
        var query = item(slot)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        let status = SecItemCopyMatching(SecretStore.attributes(query), &found)
        switch status {
        case errSecSuccess:
            guard let data = found as? Data else { return .unreadable(errSecDecode) }
            return .value(data)
        case errSecItemNotFound:
            return .absent
        default:
            // errSecInteractionNotAllowed and its kin: the item exists but cannot be reached now, and every paired peer would be a stranger if this read as empty.
            pinLog.error("could not read pins: OSStatus \(status, privacy: .public)")
            return .unreadable(status)
        }
    }

    func write(_ data: Data, to slot: PinSlot) -> Bool {
        let updated = SecItemUpdate(SecretStore.attributes(item(slot)), updateAttributes(data) as CFDictionary)
        if updated == errSecSuccess { return true }
        guard updated == errSecItemNotFound else {
            pinLog.error("could not update pins: OSStatus \(updated, privacy: .public)")
            return false
        }
        let added = SecItemAdd(SecretStore.attributes(insertAttributes(data, into: slot)), nil)
        if added != errSecSuccess {
            pinLog.error("could not add pins: OSStatus \(added, privacy: .public)")
        }
        return added == errSecSuccess
    }

    func delete(_ slot: PinSlot) -> Bool {
        let status = SecItemDelete(SecretStore.attributes(item(slot)))
        if status != errSecSuccess && status != errSecItemNotFound {
            pinLog.error("could not delete pins: OSStatus \(status, privacy: .public)")
        }
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
