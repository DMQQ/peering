/// What the phone knows about one Mac at the moment it picks a route, as yes or no. Only ``RouteAddresses`` makes
/// these, from the addresses it holds, so a fact can never claim an address the dial does not have.
struct RouteFacts: Equatable, Sendable {
    /// The phone is on Wi-Fi or wired. A phone sharing its own connection as a hotspot reports cellular.
    var phoneOnLocalNetwork: Bool
    /// Bonjour lists the Mac right now. A Mac from before 2026-12-13 stops advertising while a phone is connected, so a
    /// missing listing right after a session is not proof the Mac is gone.
    var macListedOnBonjour: Bool
    /// A LAN address that reached this Mac before.
    var hasRememberedLANAddress: Bool
    /// The Mac announced an address on this iPhone's Personal Hotspot.
    var hasHotspotAddress: Bool
    /// The Mac announced a Tailscale address and this phone is on a tailnet.
    var hasTailnetAddress: Bool
    /// Relay switched on and this Mac pinned to it.
    var relayAllowed: Bool

    init(
        phoneOnLocalNetwork: Bool, macListedOnBonjour: Bool, hasRememberedLANAddress: Bool,
        hasHotspotAddress: Bool, hasTailnetAddress: Bool, relayAllowed: Bool
    ) {
        self.phoneOnLocalNetwork = phoneOnLocalNetwork
        self.macListedOnBonjour = macListedOnBonjour
        self.hasRememberedLANAddress = hasRememberedLANAddress
        self.hasHotspotAddress = hasHotspotAddress
        self.hasTailnetAddress = hasTailnetAddress
        self.relayAllowed = relayAllowed
    }
}
