import Foundation

/// The route for one dial and what it dials, made in one step from one ``RouteAddresses`` snapshot. The only way the
/// app gets a route, so the plan and the dial can never come from two different readings of the phone's state.
public struct RouteDecision: Sendable {
    public struct Timeouts: Sendable {
        /// For an address known to be current: a Bonjour listing, a Tailscale address, the relay.
        public let current: TimeInterval
        /// For an address that may be stale (remembered, or on a hotspot): short, so the relay racing it takes over quickly.
        public let possiblyStale: TimeInterval

        public init(current: TimeInterval, possiblyStale: TimeInterval) {
            self.current = current
            self.possiblyStale = possiblyStale
        }
    }

    public let intent: RouteIntent
    public let plan: RoutePlan
    /// Nil when the plan is `.wait` or `.unavailable`.
    public let dial: RouteDial?
    let facts: RouteFacts

    init(_ intent: RouteIntent, _ addresses: RouteAddresses, timeouts: Timeouts) {
        self.intent = intent
        facts = addresses.facts
        plan = RoutePlanner.plan(intent, facts)
        dial = RouteDialer.dial(for: plan, addresses, timeouts: timeouts)
    }

    /// A paired Mac nothing can reach yet: dialled when it next appears, not refused.
    public var waitsForTheMac: Bool { plan == .wait }

    /// A launch younger than Bonjour's first sweep holds back a remote route: dialled before the sweep, the relay won and
    /// the phone stayed on it past a Mac on its own network.
    public func holdsForFirstBonjourSweep(millisecondsSinceLaunch: Double, sweepMilliseconds: Double) -> Bool {
        RoutePlanner.waitsForFirstBonjourSweep(plan, millisecondsSinceLaunch: millisecondsSinceLaunch, sweepMilliseconds: sweepMilliseconds)
    }

    /// One line for the device log: what was asked, what was chosen, and every fact it was chosen from.
    public var logLine: String {
        "route \(intent) → \(plan) from \(facts)"
    }
}
