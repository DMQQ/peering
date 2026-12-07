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

    func resumeIfNeeded() {
        for session in sessions { session.resumeIfNeeded() }
        resumeTheLastMacIfNothingIsOpen()
    }

    /// A separate path: a session that does not exist yet cannot know which Mac it is for, and this is the only case where Bonjour is consulted by name.
    private func resumeTheLastMacIfNothingIsOpen() {
        // Only the launch with nothing in it: otherwise a second dial for the same Mac would race the first and close its connection mid-handshake.
        guard sessions.isEmpty else { return }
        guard UserDefaults.standard.bool(forKey: Self.resumeKey) else { return }

        let defaults = UserDefaults.standard
        let hostID = defaults.string(forKey: Self.lastHostIDKey)
        let name = defaults.string(forKey: Self.lastHostNameKey)
        if let hostID, let relay = relayIfLANIsOutOfReach(hostID: hostID, name: name) {
            isResuming = true
            connect(to: relay)
            return
        }
        if let host = hosts.first(where: { hostID != nil ? $0.id == hostID : $0.name == name }) {
            isResuming = true
            connect(to: .discovered(host))
            return
        }

        guard let hostID else { return }

        // Dialled at once and raced against the relay, so a relaunch does not wait for Bonjour.
        if let remembered = rememberedLANHost(hostID), pins.hostIDs.contains(hostID) {
            isResuming = true
            let relay = allowsRelay
                ? relayTarget(hostID: hostID, name: name ?? displayName(forHostID: hostID) ?? String(localized: "A Mac"))
                : nil
            connect(to: .discovered(remembered), replacing: nil, timeout: Self.rememberedPathTimeout, racingRelay: relay)
            return
        }

        guard allowsRelay, pins.hostIDs.contains(hostID) else { return }

        // The same grace `enteringForeground()` gives, for a cold launch: dialling the relay before Bonjour's first sweep sent phones past a Mac on their own LAN, since the relay session gets a picture and the LAN handover's `!hasHadPicture` guard never fires.
        let elapsedMilliseconds = launchedAt.elapsedSeconds() * 1000
        guard elapsedMilliseconds >= Double(Self.localMacGrace) else {
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(
                    Self.localMacGrace - Int(elapsedMilliseconds)
                ))
                self?.resumeIfNeeded()
            }
            return
        }

        isResuming = true
        connect(to: relayTarget(hostID: hostID, name: name ?? displayName(forHostID: hostID) ?? String(localized: "A Mac")))
    }
}
