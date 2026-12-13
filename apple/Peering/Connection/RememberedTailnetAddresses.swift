import Foundation
import RemoteCore

/// The Tailscale addresses each paired Mac last announced, so a later dial can reach it without the relay.
enum RememberedTailnetAddresses {
    private static let book = RememberedAddressBook(key: "Peering.rememberedTailnetAddresses")

    static func addresses(for hostID: String) -> [String] {
        book.addresses(for: hostID)
    }

    static func remember(announced: [String], for hostID: String) {
        book.store(TailnetAddresses.pick(from: announced), for: hostID)
    }

    /// A Tailscale address typed by hand that reached this Mac, so the menu and a reconnect can use it before the Mac has announced one.
    static func remember(typed entry: String, for hostID: String) {
        book.store(TailnetAddresses.adding(typed: entry, to: addresses(for: hostID)), for: hostID)
    }
}
