import Foundation
import Network

/// Everything the phone knows about reaching one Mac. The planner's facts and the dial are both read from this one
/// value, so the planner can never pick a route the dial has no address for: a malformed remembered address counts as
/// no address at all.
public struct RouteAddresses: Sendable {
    /// A Mac dialled at one address is reached on one interface, as ``ServiceDiscovery`` counts a resolved listing.
    static let directAddressInterfaceCount = 1

    public let hostID: String
    public let name: String
    /// The phone is on Wi-Fi or wired. A phone sharing its own connection as a hotspot reports cellular.
    public var phoneOnLocalNetwork: Bool
    /// The Mac as Bonjour lists it right now. Set at init only, where an entry for another Mac is dropped.
    public let bonjourHost: DiscoveredHost?
    /// The LAN entry that reached this Mac before, by Bonjour name or address. Set at init only, like ``bonjourHost``.
    public let rememberedLANHost: DiscoveredHost?
    /// `host:port` the Mac announced on this phone's Personal Hotspot (see ``HotspotAddresses``).
    public var hotspotAddress: String?
    /// `host:port` of the Mac on Tailscale. Nil unless this phone is on a tailnet and the Mac is pinned.
    public var tailnetAddress: String?
    /// The relay dial. Nil unless the relay is switched on and the Mac is pinned to it.
    public var relay: ClientSession.Target?

    public init(
        hostID: String, name: String, phoneOnLocalNetwork: Bool,
        bonjourHost: DiscoveredHost? = nil, rememberedLANHost: DiscoveredHost? = nil,
        hotspotAddress: String? = nil, tailnetAddress: String? = nil, relay: ClientSession.Target? = nil
    ) {
        self.hostID = hostID
        self.name = name
        self.phoneOnLocalNetwork = phoneOnLocalNetwork
        // A listing for another Mac would be dialled as this one, and recorded as this one.
        self.bonjourHost = bonjourHost?.id == hostID ? bonjourHost : nil
        self.rememberedLANHost = rememberedLANHost?.id == hostID ? rememberedLANHost : nil
        self.hotspotAddress = hotspotAddress
        self.tailnetAddress = tailnetAddress
        self.relay = relay
    }

    /// The route for `intent` and its dial, from this snapshot.
    public func decide(_ intent: RouteIntent, timeouts: RouteDecision.Timeouts) -> RouteDecision {
        RouteDecision(intent, self, timeouts: timeouts)
    }

    /// Whether the connection menu offers `intent`. Agrees with ``decide(_:timeouts:)`` by construction.
    public func offers(_ intent: RouteIntent) -> Bool {
        RoutePlanner.isAvailable(intent, facts)
    }

    /// A dropped session may redial at once rather than wait for its backoff.
    public var canDialNow: Bool {
        RoutePlanner.canDialNow(facts)
    }

    /// A session on the LAN still has a network under it (Wi-Fi, cable, or the phone's own hotspot).
    public var lanSessionHasItsNetwork: Bool {
        RoutePlanner.lanSessionHasItsNetwork(facts)
    }

    var facts: RouteFacts {
        RouteFacts(
            phoneOnLocalNetwork: phoneOnLocalNetwork,
            macListedOnBonjour: bonjourHost != nil,
            hasRememberedLANAddress: rememberedLANHost != nil,
            hasHotspotAddress: hotspotHost != nil,
            hasTailnetAddress: tailnetTarget != nil,
            relayAllowed: relay != nil
        )
    }

    /// The Mac at its hotspot address, dialled directly: Bonjour cannot find it right after a session.
    var hotspotHost: DiscoveredHost? {
        guard let hotspotAddress, let parsed = DirectCandidates.parse(hotspotAddress),
              let port = NWEndpoint.Port(rawValue: parsed.port) else { return nil }
        return DiscoveredHost(
            id: hostID,
            name: name,
            endpoint: .hostPort(host: NWEndpoint.Host(parsed.host), port: port),
            protocolVersion: nil,
            interfaceCount: Self.directAddressInterfaceCount
        )
    }

    var tailnetTarget: ClientSession.Target? {
        guard let tailnetAddress, let parsed = DirectCandidates.parse(tailnetAddress) else { return nil }
        return .tailnet(hostID: hostID, name: name, host: parsed.host, port: parsed.port)
    }

    func lanHost(_ source: LANAddressSource) -> DiscoveredHost? {
        switch source {
        case .bonjour: bonjourHost
        case .remembered: rememberedLANHost
        case .hotspot: hotspotHost
        }
    }
}
