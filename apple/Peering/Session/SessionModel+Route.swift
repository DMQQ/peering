import Foundation
import Network
import PeeringKit
import RemoteCore
import os

private let routeLog = Logger(subsystem: "pl.dmq.peering", category: "route")

/// The target, timeout and rival a planned route dials with.
struct RouteDial {
    let target: ClientSession.Target
    let timeout: TimeInterval
    let racingRelay: ClientSession.Target?
}

extension SessionModel {
    /// A Mac dialled at one address is reached on one interface, as ``ServiceDiscovery`` counts a resolved listing.
    private static let directAddressInterfaceCount = 1

    /// The only place the facts for ``RoutePlanner`` are gathered.
    func routeFacts(hostID: String) -> RouteFacts {
        RouteFacts(
            phoneOnLocalNetwork: LANUpgradePolicy.canReachLAN(interface: networkContext.interface),
            macListedOnBonjour: hosts.contains { $0.id == hostID },
            hasRememberedLANAddress: rememberedLANHost(hostID) != nil,
            hasHotspotAddress: hotspotHost(hostID) != nil,
            hasTailnetAddress: tailnetTarget(hostID: hostID) != nil,
            relayAllowed: allowsRelay && pins.hostIDs.contains(hostID)
        )
    }

    /// Whether the connection menu offers `intent` for this Mac.
    func isRouteAvailable(_ intent: RouteIntent, hostID: String) -> Bool {
        RoutePlanner.isAvailable(intent, routeFacts(hostID: hostID))
    }

    func plannedRoute(_ intent: RouteIntent, hostID: String) -> RoutePlan {
        let facts = routeFacts(hostID: hostID)
        let plan = RoutePlanner.plan(intent, facts)
        routeLog.notice("route \(String(describing: intent), privacy: .public) → \(String(describing: plan), privacy: .public) from \(String(describing: facts), privacy: .public)")
        return plan
    }

    /// Dials by the planner's route and returns the plan, so a caller can act on `.wait`.
    @discardableResult
    func dial(_ intent: RouteIntent, hostID: String, name: String? = nil) -> RoutePlan {
        let plan = plannedRoute(intent, hostID: hostID)
        if let dial = routeDial(for: plan, hostID: hostID, name: name) {
            connect(to: dial.target, replacing: nil, timeout: dial.timeout, racingRelay: dial.racingRelay)
        }
        return plan
    }

    /// Nil for `.wait` and `.unavailable`, which dial nothing.
    func routeDial(for plan: RoutePlan, hostID: String, name: String?) -> RouteDial? {
        let relay = relayTarget(hostID: hostID, name: name ?? displayName(forHostID: hostID) ?? String(localized: "A Mac"))
        switch plan {
        case .lan(let source, let racing):
            guard let host = lanHost(source, hostID: hostID) else { return nil }
            // A Bonjour listing is fresh; a remembered or hotspot address may be stale, so it gets the short wait before the relay.
            let timeout = source == .bonjour ? Self.standardConnectTimeout : Self.rememberedPathTimeout
            return RouteDial(target: .discovered(host), timeout: timeout, racingRelay: racing ? relay : nil)
        case .tailnet(let racing):
            guard let tailnet = tailnetTarget(hostID: hostID) else { return nil }
            return RouteDial(target: tailnet, timeout: Self.standardConnectTimeout, racingRelay: racing ? relay : nil)
        case .relay:
            return RouteDial(target: relay, timeout: Self.standardConnectTimeout, racingRelay: nil)
        case .wait, .unavailable:
            return nil
        }
    }

    private func lanHost(_ source: LANAddressSource, hostID: String) -> DiscoveredHost? {
        switch source {
        case .bonjour: hosts.first { $0.id == hostID }
        case .remembered: rememberedLANHost(hostID)
        case .hotspot: hotspotHost(hostID)
        }
    }

    /// The Mac at its remembered hotspot address, dialled directly rather than by its Bonjour name.
    func hotspotHost(_ hostID: String) -> DiscoveredHost? {
        guard let entry = RememberedHotspotAddress.address(for: hostID),
              let parsed = DirectCandidates.parse(entry),
              let port = NWEndpoint.Port(rawValue: parsed.port) else { return nil }
        return DiscoveredHost(
            id: hostID,
            name: displayName(forHostID: hostID) ?? String(localized: "A Mac"),
            endpoint: .hostPort(host: NWEndpoint.Host(parsed.host), port: port),
            protocolVersion: nil,
            interfaceCount: Self.directAddressInterfaceCount
        )
    }
}
