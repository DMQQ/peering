import Foundation

/// Addresses kept per paired Mac across launches, one book per kind of address.
public struct RememberedAddressBook: Sendable {
    public let key: String
    // `UserDefaults` is not `Sendable` but is documented thread-safe.
    nonisolated(unsafe) private let defaults: UserDefaults

    public init(key: String, defaults: UserDefaults = .standard) {
        self.key = key
        self.defaults = defaults
    }

    private var slot: DefaultsSlot<[String: [String]]> { DefaultsSlot(key: key, defaults: defaults) }

    public func addresses(for hostID: String) -> [String] {
        slot.load().value?[hostID] ?? []
    }

    /// Replaced, not merged: a Mac that left a network stops being dialled there.
    public func store(_ addresses: [String], for hostID: String) {
        let kept = addresses.isEmpty ? nil : addresses
        guard slot.load().value?[hostID] != kept else { return }
        slot.updateOrLog(from: [:]) { $0[hostID] = kept }
    }
}
