import Foundation

/// What one planned route dials: the target, how long it gets, and the relay racing it.
public struct RouteDial: Sendable {
    public let target: ClientSession.Target
    public let timeout: TimeInterval
    public let racingRelay: ClientSession.Target?
}

/// Turns a ``RoutePlan`` into the dial for it. Reached only through ``RouteDecision``, which plans and dials from one
/// ``RouteAddresses`` snapshot.
enum RouteDialer {
    static func plan(_ intent: RouteIntent, _ addresses: RouteAddresses) -> RoutePlan {
        RoutePlanner.plan(intent, addresses.facts)
    }

    /// Nil for `.wait` and `.unavailable`, which dial nothing.
    static func dial(for plan: RoutePlan, _ addresses: RouteAddresses, timeouts: RouteDecision.Timeouts) -> RouteDial? {
        switch plan {
        case .lan(let source, let racing):
            guard let host = addresses.lanHost(source) else { return nil }
            return RouteDial(
                target: .discovered(host),
                timeout: timeout(for: source, timeouts),
                racingRelay: racing ? addresses.relay : nil
            )
        case .tailnet(let racing):
            guard let tailnet = addresses.tailnetTarget else { return nil }
            return RouteDial(target: tailnet, timeout: timeouts.current, racingRelay: racing ? addresses.relay : nil)
        case .relay:
            guard let relay = addresses.relay else { return nil }
            return RouteDial(target: relay, timeout: timeouts.current, racingRelay: nil)
        case .wait, .unavailable:
            return nil
        }
    }

    static func timeout(for source: LANAddressSource, _ timeouts: RouteDecision.Timeouts) -> TimeInterval {
        switch source {
        case .bonjour: timeouts.current
        case .remembered, .hotspot: timeouts.possiblyStale
        }
    }
}
