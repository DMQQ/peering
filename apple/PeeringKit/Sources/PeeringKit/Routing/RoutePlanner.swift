/// The app's only route decision. Each rule below is one named function, tested on its own and in the table in
/// `RoutePlannerTests`.
public enum RoutePlanner {
    public static func plan(_ intent: RouteIntent, _ facts: RouteFacts) -> RoutePlan {
        switch intent {
        case .automatic: automaticPlan(facts)
        case .lan: lanSource(facts).map { .lan($0, racingRelay: false) } ?? .unavailable
        case .relay: facts.relayAllowed ? .relay : .unavailable
        case .tailnet: facts.hasTailnetAddress ? .tailnet(racingRelay: false) : .unavailable
        }
    }

    /// Whether the connection menu offers `intent` for this Mac: exactly when a dial with it would have a route.
    public static func isAvailable(_ intent: RouteIntent, _ facts: RouteFacts) -> Bool {
        plan(intent, facts) != .unavailable
    }

    /// Whether a phone coming to the front should dial at once rather than wait out a reconnect delay.
    public static func canDialNow(_ facts: RouteFacts) -> Bool {
        automaticPlan(facts) != .wait
    }

    /// Whether a session on the LAN still has a network under it: the phone's Wi-Fi or cable, or the phone's own hotspot,
    /// which reports cellular.
    public static func lanSessionHasItsNetwork(_ facts: RouteFacts) -> Bool {
        facts.phoneOnLocalNetwork || facts.hasHotspotAddress
    }

    /// A launch younger than Bonjour's first sweep holds back a remote route: dialled before the sweep, the relay won and
    /// the phone stayed on it past a Mac on its own network.
    public static func waitsForFirstBonjourSweep(_ plan: RoutePlan, millisecondsSinceLaunch: Double, sweepMilliseconds: Double) -> Bool {
        guard millisecondsSinceLaunch < sweepMilliseconds else { return false }
        switch plan {
        case .tailnet, .relay: return true
        case .lan, .wait, .unavailable: return false
        }
    }

    /// LAN first (free and fastest), then Tailscale (free), then the relay (metered), else wait. A LAN dial races the
    /// relay so a stale address costs nothing.
    static func automaticPlan(_ facts: RouteFacts) -> RoutePlan {
        if let source = lanSource(facts) { return .lan(source, racingRelay: facts.relayAllowed) }
        if facts.hasTailnetAddress { return .tailnet(racingRelay: facts.relayAllowed) }
        if facts.relayAllowed { return .relay }
        return .wait
    }

    /// The LAN address to dial, or nil when the LAN cannot reach the Mac.
    static func lanSource(_ facts: RouteFacts) -> LANAddressSource? {
        if canUseBonjour(facts) { return .bonjour }
        if canUseHotspot(facts) { return .hotspot }
        if canUseRememberedAddress(facts) { return .remembered }
        return nil
    }

    /// A current listing is a reachable Mac whatever the phone reports (on its own hotspot it reports cellular, and the
    /// listing worked on device). An automatic dial races the relay, so a listing left over from a network just left
    /// costs nothing.
    static func canUseBonjour(_ facts: RouteFacts) -> Bool {
        facts.macListedOnBonjour
    }

    /// The phone is the hotspot (it reports cellular) and the Mac has an address on it.
    static func canUseHotspot(_ facts: RouteFacts) -> Bool {
        facts.hasHotspotAddress && !facts.phoneOnLocalNetwork
    }

    /// A remembered address is only worth dialling from a local network: from cellular it can only time out.
    static func canUseRememberedAddress(_ facts: RouteFacts) -> Bool {
        facts.hasRememberedLANAddress && facts.phoneOnLocalNetwork
    }
}
