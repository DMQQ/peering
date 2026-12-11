import Foundation

/// Where a session asks the relay for a route to its Mac and for where the Mac is. The relay's signalling socket in the app; a stand-in in tests, so a session can be carried onto a relay with no network.
struct RelayRoutes: Sendable {
    let requestSession: @Sendable (_ hostID: String, _ clientID: String, _ entitlement: RelayEntitlement, _ proof: RelayDeviceProof?) async throws -> RelaySession
    let peerLookup: @Sendable () -> RelayPeerLookup

    static let live = RelayRoutes(url: ProtocolInfo.relaySignallingURL)

    init(url: URL) {
        requestSession = { hostID, clientID, entitlement, proof in
            try await RelaySignallingConnection.requestSession(
                at: url, hostID: hostID, clientID: clientID, entitlement: entitlement, clientProof: proof
            )
        }
        peerLookup = { RelayPeerLookup(url: url) }
    }

    init(
        requestSession: @escaping @Sendable (String, String, RelayEntitlement, RelayDeviceProof?) async throws -> RelaySession,
        peerLookup: @escaping @Sendable () -> RelayPeerLookup
    ) {
        self.requestSession = requestSession
        self.peerLookup = peerLookup
    }
}
