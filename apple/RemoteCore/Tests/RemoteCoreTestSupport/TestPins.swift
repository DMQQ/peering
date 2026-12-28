import Foundation
import Security

// For the backup item's account suffix alone, which the teardown has to name.
@testable import RemoteCore

/// Fresh account per test so parallel tests cannot see each other's pins; teardown deletes the item rather than leaving the empty one `removeAll()` writes.
public struct TestPins {
    public let store: ClientPinStore
    private let service = "pl.dmq.peering.tests.clientpins"
    private let account: String

    public init() {
        account = UUID().uuidString
        store = ClientPinStore(service: service, account: account)
    }

    public func destroy() {
        _ = store.removeAll()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var backup = query
        backup[kSecAttrAccount as String] = account + KeychainClientPinBacking.backupSuffix
        SecItemDelete(backup as CFDictionary)
    }
}
