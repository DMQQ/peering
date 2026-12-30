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
        publishStateAtLaunch()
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
        watcher.onPathChange = { [weak self] in self?.networkPathChanged() }
        networkWatcher = watcher
        watcher.start()
    }

    /// For the moment a wait begins, not when the network moves (the relay case). Deferred by a turn at the call site, because it can dial.
    func considerNetworkChange() {
        networkWatcher?.judgeNow()
    }

    /// Dialling early costs a rung, not the ladder, which keeps it finite on a phone whose network flaps.
    private func networkChanged() {
        for session in sessions { session.reachabilityChanged() }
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
    /// - Parameter afterAppReturn: see ``ClientSession/verifyStillAnswering(afterAppReturn:)``.
    /// - Parameter inSystemLog: false from a network change, whose one line counts what this returns (``networkPathChanged()``).
    /// - Returns: how many sessions were asked.
    @discardableResult
    func verifyLiveSessions(afterAppReturn: Bool = false, inSystemLog: Bool = true) -> Int {
        let ready = sessions.filter { $0.phase == .ready }
        for session in ready {
            session.logEvent("\(afterAppReturn ? "App returned" : "Network changed"), checking the Mac still answers", toSystemLog: inSystemLog)
            session.wire?.verifyStillAnswering(afterAppReturn: afterAppReturn)
        }
        return ready.count
    }

    /// A new network voids the path a session proved on the old one; each relayed session knocks again at once.
    /// - Returns: how many sessions kept their path and how many began the direct path again.
    @discardableResult
    func restartDirectPaths(lanLeftAlone: Bool = false, inSystemLog: Bool = true) -> (kept: Int, restarted: Int) {
        var counts = (kept: 0, restarted: 0)
        for session in sessions where session.phase == .ready {
            if session.sessionPath?.staysThroughNetworkChange(lanLeftAlone: lanLeftAlone) == true {
                session.logEvent("Network changed without touching the Wi-Fi or cable, leaving the session as it is", toSystemLog: inSystemLog)
                counts.kept += 1
                continue
            }
            session.logEvent("Network changed, restarting the direct path from \(String(describing: session.connectionPath))", toSystemLog: inSystemLog)
            session.wire?.restartDirectPath()
            counts.restarted += 1
        }
        return counts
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

    func connect(to target: ClientSession.Target, intent: SessionLifecycle.DialIntent = .open) {
        connect(to: target, replacing: nil, intent: intent)
    }

    /// Written out rather than asked of `ClientSession/Target`, whose answer is internal to `RemoteCore`.
}
