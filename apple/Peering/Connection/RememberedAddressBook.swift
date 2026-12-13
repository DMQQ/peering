import Foundation

/// Addresses kept per paired Mac across launches, one book per kind of address.
struct RememberedAddressBook {
    let key: String

    func addresses(for hostID: String) -> [String] {
        load()[hostID] ?? []
    }

    /// Replaced, not merged: a Mac that left a network stops being dialled there.
    func store(_ addresses: [String], for hostID: String) {
        var all = load()
        let kept = addresses.isEmpty ? nil : addresses
        guard all[hostID] != kept else { return }
        all[hostID] = kept
        guard let data = try? JSONEncoder().encode(all) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() -> [String: [String]] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [:] }
        return (try? JSONDecoder().decode([String: [String]].self, from: data)) ?? [:]
    }
}
