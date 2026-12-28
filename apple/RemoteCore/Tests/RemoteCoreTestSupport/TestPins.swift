import Foundation

// For the store's internal initialiser and the Keychain layout the teardown has to name.
@testable import RemoteCore

/// Fresh account per test so parallel tests cannot see each other's pins; teardown deletes the items rather than leaving the empty one `removeAll()` writes.
public struct TestPins {
    public let store: ClientPinStore
    private let items: KeychainPinBacking

    public init() {
        items = .pairedMacs(service: "pl.dmq.peering.tests.clientpins", account: UUID().uuidString)
        store = ClientPinStore(backing: items)
    }

    public func destroy() {
        _ = items.delete(.primary)
        _ = items.delete(.backup)
    }
}
