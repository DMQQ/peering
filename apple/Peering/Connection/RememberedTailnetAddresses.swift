import Foundation
import RemoteCore

/// The Tailscale addresses each paired Mac last announced, so a later dial can reach it without the relay.
enum RememberedTailnetAddresses {
    private static let key = "Peering.rememberedTailnetAddresses"

    static func addresses(for hostID: String) -> [String] {
        load()[hostID] ?? []
    }

    /// Replaced on every announcement, so a Mac that left its tailnet stops being dialled there.
    static func remember(announced: [String], for hostID: String) {
        var all = load()
        let picked = TailnetAddresses.pick(from: announced)
        guard all[hostID] != (picked.isEmpty ? nil : picked) else { return }
        all[hostID] = picked.isEmpty ? nil : picked
        guard let data = try? JSONEncoder().encode(all) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private static func load() -> [String: [String]] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [:] }
        return (try? JSONDecoder().decode([String: [String]].self, from: data)) ?? [:]
    }
}
