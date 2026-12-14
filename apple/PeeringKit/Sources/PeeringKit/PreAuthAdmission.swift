import Foundation
import RemoteCore

/// Whether a new connection from `address` may start a handshake, given the ones that have not authenticated yet.
public enum PreAuthAdmission {
    public static let maximumInTotal = 8
    public static let maximumPerAddress = 2
    /// Every relayed connection is given an address of its own, so the per-address cap never applies there; strangers through the relay share this smaller allowance instead, leaving room for the LAN.
    public static let maximumRelayed = 4
    public static let relayedAddressPrefix = "relay-"

    public enum Decision: Sendable, Equatable {
        case admit
        case tooManyInTotal
        case tooManyFromAddress
        case tooManyRelayed
    }

    /// `presentsPinnedKey`: the transport already proved a key this Mac paired with, so the connection is no stranger and is never refused for room, or a flood of strangers would keep the owner's phone out.
    public static func decide(unauthenticatedAddresses: [String], newAddress: String, presentsPinnedKey: Bool = false) -> Decision {
        if presentsPinnedKey { return .admit }
        if unauthenticatedAddresses.count >= maximumInTotal { return .tooManyInTotal }
        if newAddress.hasPrefix(relayedAddressPrefix),
           unauthenticatedAddresses.filter({ $0.hasPrefix(relayedAddressPrefix) }).count >= maximumRelayed {
            return .tooManyRelayed
        }
        if unauthenticatedAddresses.filter({ $0 == newAddress }).count >= maximumPerAddress { return .tooManyFromAddress }
        return .admit
    }

    /// Control frames before the session is ready are hellos and pairing steps, a few hundred bytes each.
    public static let maximumFrameBeforeReady: UInt32 = FrameDecoder.unprovenPeerFrameLimit
}
