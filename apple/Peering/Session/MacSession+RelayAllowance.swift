import Foundation
import PeeringKit
import RemoteCore

extension MacSession {
    /// Asked after every connection close, because the relay ends a session for a spent allowance by going silent: nothing on the cut connection says why, and the reconnect that finds out comes seconds later. `afterRelayDrop` is a relayed session that ended without the user ending it.
    func askRelayAllowance(afterRelayDrop: Bool) {
        guard let wire else { return }
        // Still before the caller closes the stretch, so the live relayed time is counted. The report is rebased to now so the ask failing leaves the relay's figure less this session, not this device's own sum.
        if let report = model.relayRemainingSecondsFromRelay, report.seconds > 0,
           let left = model.relaySecondsRemainingEstimate,
           RelayAllowance.windowNumber(at: report.receivedAt) == model.relayWindowNumber {
            model.relayRemainingSecondsFromRelay = RelayRemainingReport(seconds: left, receivedAt: Date())
        }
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
