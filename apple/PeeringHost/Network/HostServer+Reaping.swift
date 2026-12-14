import Foundation
import os
import RemoteCore

extension HostServer {
    func startReaper() {
        let reaper = DispatchSource.makeTimerSource(queue: queue)
        reaper.schedule(deadline: .now() + Self.reaperInterval, repeating: Self.reaperInterval)
        reaper.setEventHandler { [weak self] in self?.reapSilentSessions() }
        reaper.resume()
        self.reaper = reaper
    }

    /// Well under the silence limit, so a session ends within a few seconds of going quiet.
    private static let reaperInterval: TimeInterval = 5

    /// Ends sessions whose client has stopped answering.
    private func reapSilentSessions() {
        reapStalePairingAndTunnels()
        for session in connections.sessions where !session.isVideoConnection {
            // A person has to find the Mac and click, so this wait is longer, and ends as a declined pairing so the card on the Mac goes away.
            if session.isAwaitingApproval {
                if session.silence > SessionSilenceLimits.approval { session.resolveApproval(approved: false) }
                continue
            }
            // The person is comparing six digits and the phone sends nothing meanwhile. The pairing gate's hold limit ends this wait: the handshake's 30 s cut off anyone who took longer to read the code.
            if session.isAwaitingConfirmation { continue }
            guard session.silence > session.silenceLimit else { continue }
            if session.isAuthorized {
                session.endedForSilence = true
                sessionLog.notice("A device stopped answering; ending its session")
            } else {
                sessionLog.notice("An unauthenticated connection stopped answering; ending its handshake")
            }
            if session.isAuthorized { HostSessionFacts.shared.silent(clientID: session.clientID, inBackground: session.pictureState.inBackground) }
            session.cancel()
        }
    }
}
