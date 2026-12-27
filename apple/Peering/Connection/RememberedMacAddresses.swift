import Foundation
import PeeringKit
import RemoteCore

/// The addresses each paired Mac announced in earlier sessions, kept across launches so a later dial can reach it
/// without Bonjour or the relay. Read only by ``SessionModel/routeAddresses(hostID:name:)``.
enum RememberedMacAddresses {
    private static let tailnet = RememberedAddressBook(key: "Peering.rememberedTailnetAddresses")
    private static let hotspot = RememberedAddressBook(key: "Peering.rememberedHotspotAddress")

    /// Every kind of address is updated from one announcement, so none is left from a network the Mac has left.
    static func record(announced: [String], for hostID: String) {
        tailnet.store(TailnetAddresses.pick(from: announced), for: hostID)
        hotspot.store(HotspotAddresses.pick(from: announced).map { [$0] } ?? [], for: hostID)
    }

    /// A Tailscale address typed by hand that reached this Mac, usable before the Mac has announced one.
    static func record(typedTailnetAddress entry: String, for hostID: String) {
        tailnet.store(TailnetAddresses.adding(typed: entry, to: tailnet.addresses(for: hostID)), for: hostID)
    }

    static func tailnetAddress(for hostID: String) -> String? {
        tailnet.addresses(for: hostID).first
    }

    static func hotspotAddress(for hostID: String) -> String? {
        hotspot.addresses(for: hostID).first
    }
}
