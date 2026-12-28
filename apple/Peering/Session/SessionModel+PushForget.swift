import Foundation
import PeeringKit
import RemoteCore
import os

private let forgetLog = Logger(subsystem: "pl.dmq.peering", category: "push-forget")

extension SessionModel {
    /// Called once a deliberate Disconnect has finished: a Mac that was not told stays owed until a free path reaches it.
    func pushForgetFinished(hostID: String, outcome: PushTokenForgetOutcome) {
        switch outcome {
        case .told:
            PushForgetDebtStore.shared.clear(hostID)
        case .notTold(let reason):
            forgetLog.notice("the Mac was not told to forget the push token (\(String(describing: reason), privacy: .public)); it stays owed")
            PushForgetDebtStore.shared.owe(hostID)
            deliverOwedPushForgets()
        }
    }

    /// Dials every owed Mac the policy allows, over a path that costs nothing, to deliver the forget. Run after a failed Disconnect and on every return to the foreground.
    func deliverOwedPushForgets() {
        guard let identity, identityFailure == nil, deviceIDIsRead() else { return }
        // Pins that cannot be read list no Mac, and every debt would be cleared as owed to a Mac no longer paired.
        guard !pins.isUnreadable else { return }
        let store = PushForgetDebtStore.shared
        let now = Date()
        for hostID in store.current.hostIDs {
            guard pins.hostIDs.contains(hostID) else {
                store.clear(hostID)
                continue
            }
            let addresses = routeAddresses(hostID: hostID)
            guard let target = freeTarget(for: addresses),
                  PushForgetPolicy.shouldTry(
                      hostID: hostID,
                      debt: store.current,
                      reachableBy: reachableKinds(addresses),
                      lastAttempt: store.lastAttempt(of: hostID),
                      now: now,
                      realSessionOpen: sessions.contains { $0.hostID == hostID && $0.isLive }
                  ),
                  store.beginAttempt(hostID, now: now)
            else { continue }
            let session = ClientSession(identity: identity, clientID: device.id, clientName: device.name, pins: pins, onEvent: { _ in })
            Task {
                let outcome = await session.forgetPushTokenQuietly(on: target, timeout: Self.standardConnectTimeout)
                store.endAttempt(hostID)
                if outcome == .told { store.clear(hostID) }
                forgetLog.notice("quiet forget to a Mac: \(String(describing: outcome), privacy: .public)")
            }
        }
    }

    private func reachableKinds(_ addresses: RouteAddresses) -> Set<PathKind> {
        var kinds: Set<PathKind> = []
        if addresses.offers(.lan) { kinds.insert(.lan) }
        if addresses.offers(.tailnet) { kinds.insert(.tailnet) }
        if addresses.offers(.relay) { kinds.insert(.relay) }
        return kinds
    }

    /// The LAN or a direct address, never the relay.
    private func freeTarget(for addresses: RouteAddresses) -> ClientSession.Target? {
        for intent in [RouteIntent.lan, .tailnet] where addresses.offers(intent) {
            if let dial = addresses.decide(intent, timeouts: Self.routeTimeouts).dial { return dial.target }
        }
        return nil
    }
}
