import Foundation
import PeeringKit
import RemoteCore

extension MacSession {
    /// Asked after every connection close, because the relay ends a session for a spent allowance by going silent: nothing on the cut connection says why, and the reconnect that finds out comes seconds later. `afterRelayDrop` is a relayed session that ended without the user ending it.
    func askRelayAllowance(afterRelayDrop: Bool) {
        guard let wire else { return }
        // The figure from before the session says nothing about what it spent.
        model.relayRemainingSecondsFromRelay = nil
        Task { @MainActor [weak self] in
            guard let answer = await wire.askRelayRemaining(), let self else { return }
            guard case .seconds(let seconds) = answer else { return }
            model.relayRemainingSecondsFromRelay = RelayRemainingReport(seconds: TimeInterval(seconds), receivedAt: Date())
            logEvent("The relay has \(seconds)s of allowance left")
            // Back up already (a reconnect that worked) means the figure is not what ended anything.
            guard seconds == 0, afterRelayDrop, phase != .ready, model.relaySessionDropped else { return }
            applyRelayQuotaExceeded()
        }
    }
}
