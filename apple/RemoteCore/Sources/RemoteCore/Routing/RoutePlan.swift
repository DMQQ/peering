/// Which way the user asked to reach the Mac: automatic picks the best route, the others are the connection menu's choices.
public enum RouteIntent: CaseIterable, Sendable {
    case automatic, lan, relay, tailnet
}

/// Where a LAN dial gets the Mac's address from.
public enum LANAddressSource: Equatable, Sendable {
    case bonjour
    case remembered
    case hotspot
}

/// The one route a dial takes.
public enum RoutePlan: Equatable, Sendable {
    case lan(LANAddressSource, racingRelay: Bool)
    case tailnet(racingRelay: Bool)
    case relay
    /// Automatic only: the Mac is paired but nothing can reach it yet. Waited for, not refused.
    case wait
    /// An explicit choice this Mac cannot be reached by right now. The menu disables it.
    case unavailable
}
