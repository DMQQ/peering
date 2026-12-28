import Foundation
import PeeringKit
import RemoteCore
import os

private let routeLog = Logger(subsystem: "pl.dmq.peering", category: "route")

/// How the app reaches a paired Mac. Views call ``openMac(hostID:by:name:)`` and ``offersRoute(_:hostID:)`` and
/// nothing else; which route is taken is decided in RemoteCore (``RouteDecision``) from one snapshot read here.
extension SessionModel {
    static let routeTimeouts = RouteDecision.Timeouts(current: standardConnectTimeout, possiblyStale: rememberedPathTimeout)

    /// Opens a paired Mac by `intent`. A Mac nothing can reach yet is waited for and dialled when Bonjour next lists it, for as long as ``MacWait/patience``.
    /// - Parameter takingOver: the person chose to displace the phone that is using this Mac. Said for this dial only.
    func openMac(hostID: String, by intent: RouteIntent = .automatic, name: String? = nil, takingOver: Bool = false) {
        onceReadyToDial { [weak self] in
            guard let self else { return }
            let decision = routeDecision(intent, hostID: hostID, name: name)
            if decision.waitsForTheMac { waitForMac(hostID: hostID) } else { stopWaitingForMac() }
            guard let dial = decision.dial else { return }
            connect(dial, intent: takingOver ? .takeOver : .open)
        }
    }

    /// Runs `action` at once, or after the first network report in the moment after launch.
    func onceNetworkIsKnown(_ action: @escaping @MainActor () -> Void) {
        guard let networkWatcher else { return action() }
        networkWatcher.firstReport.whenReported(action)
    }

    /// A planned dial, its target, timeout and rival passed as one value so none can be swapped.
    @discardableResult
    func connect(_ dial: RouteDial, replacing old: MacSession? = nil, intent: SessionLifecycle.DialIntent) -> Bool {
        connect(to: dial.target, replacing: old, timeout: dial.timeout, racingRelay: dial.racingRelay, intent: intent)
    }

    /// Whether the connection menu offers `intent` for this Mac. Agrees with what ``openMac(hostID:by:name:)`` dials.
    func offersRoute(_ intent: RouteIntent, hostID: String) -> Bool {
        routeAddresses(hostID: hostID).offers(intent)
    }

    /// The decision for one dial, logged so the device log shows which route was taken and why.
    func routeDecision(_ intent: RouteIntent, hostID: String, name: String? = nil) -> RouteDecision {
        let decision = routeAddresses(hostID: hostID, name: name).decide(intent, timeouts: Self.routeTimeouts)
        routeLog.notice("\(decision.logLine, privacy: .public)")
        return decision
    }

    /// The only place the app reads what it knows about reaching one Mac.
    func routeAddresses(hostID: String, name: String? = nil) -> RouteAddresses {
        let pinned = pins.hostIDs.contains(hostID)
        let name = name ?? macName(hostID: hostID)
        return RouteAddresses(
            hostID: hostID,
            name: name,
            phoneOnLocalNetwork: LANUpgradePolicy.canReachLAN(interface: networkContext.interface),
            bonjourHost: hosts.first { $0.id == hostID },
            rememberedLANHost: lastLANHosts[hostID],
            hotspotAddress: RememberedMacAddresses.hotspotAddress(for: hostID),
            tailnetAddress: pinned && TailnetPresence.isUp ? RememberedMacAddresses.tailnetAddress(for: hostID) : nil,
            relay: pinned && allowsRelay ? relayTarget(hostID: hostID, name: name) : nil
        )
    }
}
