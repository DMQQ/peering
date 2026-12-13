/// What the phone knows about one Mac at the moment it picks a route. Every route decision in the app reads these and
/// nothing else, so the menu, a tap, a relaunch and a reconnect cannot disagree about whether the LAN is there.
public struct RouteFacts: Equatable, Sendable {
    /// The phone is on Wi-Fi or wired. A phone sharing its own connection as a hotspot reports cellular.
    public var phoneOnLocalNetwork: Bool
    /// Bonjour lists the Mac right now. The Mac stops advertising while a phone is connected, so a missing listing
    /// right after a session is expected and not proof the Mac is gone.
    public var macListedOnBonjour: Bool
    /// A LAN address that reached this Mac before.
    public var hasRememberedLANAddress: Bool
    /// The Mac announced an address on this iPhone's Personal Hotspot.
    public var hasHotspotAddress: Bool
    /// The Mac announced a Tailscale address and this phone is on a tailnet.
    public var hasTailnetAddress: Bool
    /// Relay switched on and this Mac pinned to it.
    public var relayAllowed: Bool

    public init(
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
