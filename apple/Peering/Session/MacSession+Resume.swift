import Foundation
import PeeringKit
import RemoteCore
import os

/// What the app tells a session's lifecycle about the world around it. What follows, a dial or nothing, is the lifecycle's to say.
extension MacSession {
    /// Only read for a Mac that could be dialled: gathering the routes is not free, and most sessions asked are simply up.
    private var canDialNow: Bool {
        guard lifecycle.isReconnecting || lifecycle.hasGivenUpResuming, let hostID else { return false }
        return model.routeAddresses(hostID: hostID).canDialNow
    }

    /// The network or the list of Macs nearby changed.
    func reachabilityChanged() {
        handle(.reachabilityChanged(canDialNow: canDialNow))
    }

    func appReturned() {
        handle(.appReturned(canDialNow: canDialNow))
    }

    /// The person asked for this Mac from outside its screen, by answering one of its notifications: what Retry does.
    func resumeWithoutWaiting() {
        handle(.retryPressed)
    }

    /// Called from the poll this session runs, the one thing still ticking when a dial has stopped answering: every other end is reached by a failure arriving, and a Mac that never answers sends none.
    func checkReconnectWindow() {
        let wasGivenUp = lifecycle.hasGivenUpResuming
        handle(.reconnectWindowChecked)
        if lifecycle.hasGivenUpResuming, !wasGivenUp {
            sessionLog.error("no answer from the Mac in \(Int(self.lifecycle.ladder.window))s, giving up")
        }
    }
}
