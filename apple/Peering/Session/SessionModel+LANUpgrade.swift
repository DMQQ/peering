import Foundation
import PeeringKit
import RemoteCore
import os

extension SessionModel {
    private var hasSessionOffTheLAN: Bool {
        // A QUIC session moves its own connection onto the LAN when the Mac is reachable there; a new LAN session would only interrupt it.
        sessions.contains { $0.phase == .ready && $0.sessionPath?.isOnLAN != true && $0.wire?.isOnQuic != true }
    }

    /// Called when the Mac list or the network path changes. Looks again every few seconds for as long as a session is
    /// ready and off the LAN, and moves it once the Mac has stayed in view: a short interruption beats staying on a worse
    /// path until the user notices. One missed trigger (the Mac not yet in view, a failed dial) no longer leaves the
    /// session there for good.
    func considerLANUpgrade() {
        guard lanUpgradeTask == nil, hasSessionOffTheLAN else { return }
        lanUpgradeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(LANUpgradePolicy.settleSeconds))
            while !Task.isCancelled {
                guard let self, hasSessionOffTheLAN else { break }
                if LANUpgradePolicy.canReachLAN(interface: networkContext.interface) { upgradeSessionsToLAN() }
                try? await Task.sleep(for: .seconds(LANUpgradePolicy.pollSeconds))
            }
            self?.lanUpgradeTask = nil
        }
    }

    /// A different network is a new chance: the attempts counted against the last one say nothing about this one.
    func networkPathChangedForLANUpgrade() {
        lanUpgradeLedger.networkChanged()
        sessionLog.notice("LAN upgrade: network changed, interface \(self.networkContext.interface, privacy: .public), \(self.sessions.filter { $0.phase == .ready && $0.sessionPath?.isOnLAN != true }.count, privacy: .public) session(s) off the LAN")
        if hasSessionOffTheLAN, LANUpgradePolicy.canReachLAN(interface: networkContext.interface) {
            // A browser started on the old network can miss the Mac on the new one.
            restartBrowsing()
        }
        considerLANUpgrade()
    }

    func mayTryLANUpgrade(hostID: String, path: ConnectionPath?) -> Bool {
        lanUpgradeLedger.mayTry(hostID: hostID, path: path)
    }

    func claimLANUpgradeAttempt(hostID: String, path: ConnectionPath?) -> Bool {
        lanUpgradeLedger.claim(hostID: hostID, path: path)
    }

    /// Asked of the LAN first, off to the side: the session in use is only replaced once the Mac has answered there, so a LAN that cannot be reached never interrupts the relay.
    private func upgradeSessionsToLAN() {
        for session in sessions where session.phase == .ready && session.wire?.isOnQuic != true {
            guard let hostID = session.hostID, let host = hosts.first(where: { $0.id == hostID }) else {
                session.logEvent("LAN upgrade skipped: the Mac is not visible on this network")
                continue
            }
            guard mayTryLANUpgrade(hostID: hostID, path: session.connectionPath) else {
                session.logEvent("LAN upgrade skipped: the attempts allowed on this network are used up")
                continue
            }
            guard lanProbesInFlight.insert(hostID).inserted else { continue }
            Task { [weak self, weak session] in
                let began = ContinuousClock.now
                let reachable = await LANProbe.isReachable(host.endpoint)
                guard let self else { return }
                lanProbesInFlight.remove(hostID)
                let elapsed = (ContinuousClock.now - began).formatted(.units(allowed: [.milliseconds], width: .narrow))
                session?.logEvent(reachable ? "LAN probe answered in \(elapsed)" : "LAN probe got no answer in \(elapsed), staying put")
                guard reachable, let session, session.phase == .ready, session.sessionPath?.isOnLAN != true,
                      claimLANUpgradeAttempt(hostID: hostID, path: session.connectionPath)
                else { return }
                session.logEvent("The Mac answered on this network, moving to the LAN")
                isResuming = true
                reconnect(session, to: .discovered(host))
            }
        }
    }
}
