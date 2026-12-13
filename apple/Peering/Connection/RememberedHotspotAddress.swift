import Foundation
import RemoteCore

/// The address each paired Mac last announced on this iPhone's Personal Hotspot. Bonjour cannot find the Mac right
/// after a session (it stops advertising while a phone is connected), so a relaunch dials this instead.
enum RememberedHotspotAddress {
    private static let book = RememberedAddressBook(key: "Peering.rememberedHotspotAddress")

    static func address(for hostID: String) -> String? {
        book.addresses(for: hostID).first
    }

    static func remember(announced: [String], for hostID: String) {
        book.store(HotspotAddresses.pick(from: announced).map { [$0] } ?? [], for: hostID)
    }
}
