import PeeringKit
import RemoteCore
import SwiftUI

extension SessionModel {
    // MARK: - Relay presence

    /// An empty answer is not news: `hostPresence` returns nothing on an error or no network, so a round that learned nothing leaves what was known.
    /// Called by the Connect tab while on screen; nothing polls in the background.
    func refreshRelayPresence() async {
        let hostIDs = pairedHostIDs
        guard !hostIDs.isEmpty, allowsRelay else {
            if !allowsRelay { relayPresence.removeAll() }
            return
        }

        let (answers, reachable) = await RelaySignallingConnection.hostPresence(
            at: ProtocolInfo.relaySignallingURL,
            hostIDs: hostIDs
        )
        relayReachable = reachable
        guard !answers.isEmpty else { return }

        // Replaced rather than merged: a Mac that has gone is absent from the answer, and merging would leave a stale `true`.
        relayPresence = answers
        var states: [String: SharedStore.KnownMac.Reported] = [:]
        for hostID in hostIDs {
            switch reachability(ofHost: hostID) {
            case .nearby, .viaRelay: states[hostID] = .online
            case .notRegistered: states[hostID] = .offline
            case .unknown: break
            }
        }
        report(states, from: .relayPresence)
    }

    /// The network or the list of Macs changed, or something wants the Macs back: each session is told, and a wait worth cutting short is.
    func resumeIfNeeded() {
        for session in sessions { session.reachabilityChanged() }
        restoreTheLastMacIfNothingIsOpen()
    }

    func restoreTheLastMacIfNothingIsOpen() {
        onceReadyToDial { [weak self] in self?.resumeTheLastMacIfNothingIsOpen() }
    }

    /// A separate path: a session that does not exist yet cannot know which Mac it is for, and this is the only case where Bonjour is consulted by name.
    private func resumeTheLastMacIfNothingIsOpen() {
        // Only the launch with nothing in it: otherwise a second dial for the same Mac would race the first and close its connection mid-handshake.
        guard sessions.isEmpty else { return }
        guard UserDefaults.standard.bool(forKey: Self.resumeKey) else { return }

        guard let last = LastMacStore().lastMac else { return }
        let hostID = last.hostID
        let name = last.name
        guard let hostID else {
            // A Mac remembered from before IDs were kept: only Bonjour can find it, by name.
            guard let host = hosts.first(where: { $0.name == name }) else { return }
            connect(to: .discovered(host), intent: .restore)
            return
        }

        let decision = routeDecision(.automatic, hostID: hostID, name: name)
        let elapsedMilliseconds = launchedAt.elapsedSeconds() * 1000
        if decision.holdsForFirstBonjourSweep(millisecondsSinceLaunch: elapsedMilliseconds, sweepMilliseconds: Double(Self.localMacGrace)) {
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(Self.localMacGrace - Int(elapsedMilliseconds)))
                self?.resumeIfNeeded()
            }
            return
        }
        guard let dial = decision.dial else { return }
        connect(dial, intent: .restore)
    }
}
