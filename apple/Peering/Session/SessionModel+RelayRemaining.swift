import Foundation
import os
import PeeringKit
import RemoteCore

private let relayAskLog = Logger(subsystem: "pl.dmq.peering", category: "relay")

extension SessionModel {
    static func storedRelayReport() -> RelayRemainingReport? {
        UserDefaults.standard.data(forKey: PreferenceKeys.relayRemainingReport)
            .flatMap { try? JSONDecoder().decode(RelayRemainingReport.self, from: $0) }
    }

    static func storeRelayReport(_ report: RelayRemainingReport?) {
        guard let report, let data = try? JSONEncoder().encode(report) else {
            UserDefaults.standard.removeObject(forKey: PreferenceKeys.relayRemainingReport)
            return
        }
        UserDefaults.standard.set(data, forKey: PreferenceKeys.relayRemainingReport)
    }

    /// Asked at launch and on every return to the foreground, so the home screen shows the relay's own count rather than this phone's sum of recorded sessions.
    func askRelayRemainingIfDue() {
        let hostID = RelayRemainingAskPolicy.macToAsk(paired: pairedHostIDs, lastConnected: lastConnectedAt)
        let now = Date()
        guard RelayRemainingAskPolicy.shouldAsk(
            isMetered: entitlement.relayLimit != .unlimited,
            hasIdentity: identity != nil,
            macID: hostID,
            relayedSessionLive: !relayLiveSegments.isEmpty,
            lastAskedAt: lastRelayRemainingAskAt,
            now: now
        ), let hostID, let identity else { return }
        lastRelayRemainingAskAt = now
        let clientID = device.id
        let entitlement = relayEntitlement
        Task { @MainActor [weak self] in
            let proof: RelayDeviceProof?
            do {
                proof = try RelayDeviceProof.makeClientProof(clientID: clientID, identity: identity)
            } catch {
                relayAskLog.notice("relay allowance proof failed: \(String(describing: error), privacy: .public)")
                proof = nil
            }
            let answer = await RelaySignallingConnection.relayRemaining(
                at: ProtocolInfo.relaySignallingURL,
                hostID: hostID,
                clientID: clientID,
                entitlement: entitlement,
                clientProof: proof
            )
            guard let self else { return }
            guard case .seconds(let seconds) = answer else {
                relayAskLog.notice("relay allowance not available on this ask")
                return
            }
            relayRemainingSecondsFromRelay = RelayRemainingReport(seconds: TimeInterval(seconds), receivedAt: Date())
        }
    }
}
