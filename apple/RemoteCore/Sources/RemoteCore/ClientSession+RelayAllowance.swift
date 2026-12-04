import Foundation

extension ClientSession {
    /// Asks the relay what is left of this phone's allowance. `nil` when it could not be asked: no relay access on this session, offline, or a relay that predates the question.
    public func askRelayRemaining() async -> RelayRemainingAnswer? {
        guard let access = relayAccess else { return nil }
        let proof = try? RelayDeviceProof.makeClientProof(clientID: clientID, identity: identity)
        return await RelaySignallingConnection.relayRemaining(
            at: ProtocolInfo.relaySignallingURL,
            hostID: access.hostID,
            clientID: clientID,
            entitlement: access.entitlement,
            clientProof: proof
        )
    }
}
