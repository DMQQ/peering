import Foundation
import PeeringKit
import Observation
import RemoteCore
import SwiftUI
import UIKit
import WidgetKit
import os

extension SessionModel {
    // MARK: - Discovery

    func start() {
        guard identityFailure == nil else { return }
        // Anything on the Lock Screen from a previous run describes a session this process did not survive.
        SessionActivity.shared.adoptOrphan()
        LiveActivityTokens.shared.deliver = { [weak self] payload in
            self?.activeSession?.wire?.sendActivityToken(payload)
        }
        LiveActivityTokens.shared.startObservingPushToStart()
        browser.onEvent = { [weak self] event in
            // Bound once outside the `Task`: a `weak self` is a mutable variable and reading it from an outliving closure is a data race.
            guard let self else { return }
            // HostBrowser reports from its own queue, and each of these touches observable state.
            Task { @MainActor in self.apply(event) }
        }

        // Started with the app, not at the first drop: the watcher compares against the path of the last dial, so one begun at a drop would call its first update a change.
        let watcher = NetworkPathWatcher()
        watcher.hasSomethingToPutBack = { [weak self] in
            self?.sessions.contains { $0.isResumingAfterDrop } ?? false
        }
        watcher.onUsableChange = { [weak self] in self?.networkChanged() }
        watcher.onPathChange = { [weak self] in
            if let self {
                let context = self.networkContext
                let leftLANAlone = self.networkWatcher?.lastChangeLeftLANAlone ?? false
                sessionLog.notice("""
                    network path changed, now \(context.interface, privacy: .public) \
                    · expensive \(context.isExpensive, privacy: .public) · constrained \(context.isConstrained, privacy: .public) \
                    · change \(context.pathChanges, privacy: .public) · wifi or cable left alone \(leftLANAlone, privacy: .public)
                    """)
            }
            self?.dropLANSessionsWhoseNetworkLeft()
            self?.verifyLiveSessions()
            self?.restartDirectPaths(lanLeftAlone: self?.networkWatcher?.lastChangeLeftLANAlone ?? false)
            self?.networkPathChangedForLANUpgrade()
        }
        networkWatcher = watcher
        watcher.start()
    }

    /// For the moment a wait begins, not when the network moves (the relay case). Deferred by a turn at the call site, because it can dial.
    func considerNetworkChange() {
        networkWatcher?.judgeNow()
    }

    /// Only for a Mac on its way back.
    /// The counter is deliberately not reset, which keeps the ladder finite on a phone whose network flaps; dialling early costs a rung, not the ladder.
    private func networkChanged() {
        for session in sessions where session.isResumingAfterDrop {
            session.stopReconnecting()
            session.resumeIfNeeded()
        }
    }

    /// A LAN session cannot outlive the Wi-Fi or cable it runs on, and its socket gives no sign that it died, so it is ended here rather than after a ping times out.
    func dropLANSessionsWhoseNetworkLeft() {
        for session in sessions where session.phase == .ready && session.connectionPath == .lan {
            if let hostID = session.hostID, routeAddresses(hostID: hostID).lanSessionHasItsNetwork { continue }
            // A QUIC session that may use the relay is carried onto it instead (``restartDirectPaths()``); ending it first threw the carry-over away.
            if session.wire?.isOnQuic == true, session.wire?.relayAccess != nil {
                session.logEvent("The Wi-Fi or cable is gone (now \(networkContext.interface)), carrying the QUIC session onto the relay")
                continue
            }
            session.logEvent("The Wi-Fi or cable is gone (now \(networkContext.interface)), ending the LAN session")
            session.wire?.abandonBecauseNetworkLeft()
        }
    }

    /// Asks every connected Mac to answer now, so a connection that died with the old network or suspension is redialled at once rather than after the silence watchdog.
    func verifyLiveSessions() {
        for session in sessions where session.phase == .ready {
            session.logEvent("Network changed, checking the Mac still answers")
            session.wire?.verifyStillAnswering()
            if !session.isVideoStreaming {
                session.wire?.retryVideoAfterNetworkChange()
            }
        }
    }

    /// A new network voids the path a session proved on the old one; each relayed session knocks again at once.
    func restartDirectPaths(lanLeftAlone: Bool = false) {
        for session in sessions where session.phase == .ready {
            // Restarting a LAN session without a mover carries it onto the relay, which a change that never touched its network must not do.
            // On the LAN now, not dialled there: restarting a relayed session that moved onto the LAN would carry it off a working path.
            if lanLeftAlone, session.sessionPath?.isOnLAN == true {
                session.logEvent("Network changed without touching the Wi-Fi or cable, leaving the LAN session as it is")
                continue
            }
            session.logEvent("Network changed, restarting the direct path from \(String(describing: session.connectionPath))")
            session.wire?.restartDirectPath()
        }
    }

    func startBrowsing() {
        guard browsesForMacs else { return }
        browser.start()
    }

    func restartBrowsing() {
        browseStatus = String(localized: "Looking for Macs on this network…")
        guard browsesForMacs else { return }
        browser.stop()
        browser.start()
    }

    /// False only in a UI test launched into a seeded state, whose Mac list must not change under it.
    private var browsesForMacs: Bool {
        #if DEBUG
        PreviewState.requestedAtLaunch == nil
        #else
        true
        #endif
    }

    /// Any Mac, not the one on screen: gating on the active session's phase would enable the row the moment the user looked at a Mac that had finished.
    var isBusy: Bool { hasOpenSession }

    func connect(to target: ClientSession.Target) {
        connect(to: target, replacing: nil)
    }

    /// Written out rather than asked of `ClientSession/Target`, whose answer is internal to `RemoteCore`.
}
