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
        store(TailnetAddresses.pick(from: announced), for: hostID)
    }

    /// A Tailscale address typed by hand that reached this Mac, so the menu and a reconnect can use it before the Mac has announced one.
    static func remember(typed entry: String, for hostID: String) {
        store(TailnetAddresses.adding(typed: entry, to: addresses(for: hostID)), for: hostID)
    }

    private static func store(_ picked: [String], for hostID: String) {
        var all = load()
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
