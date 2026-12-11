import Foundation

/// How a session's picture reaches this end. Every screen, badge and event reads this one value; a new way through is a new case here and a line in ``Candidate``, nowhere else.
public enum PathKind: String, Sendable, Equatable, CaseIterable {
    /// The network both devices share.
    case lan
    /// Straight over IPv6: no NAT, only a firewall the knock opens.
    case ipv6
    /// A port the Mac's router forwards to it on request (UPnP, NAT-PMP, PCP).
    case forward
    /// An IPv4 mapping opened by both ends sending at once.
    case punched
    /// The user's own Tailscale network, which may itself relay.
    case tailnet
    case relay

    /// ICE's candidate-pair priority: the shared network first, then what needs no NAT, then IPv4 through one, then a tunnel that may be relayed by someone else. Higher is better.
    public var rank: Int {
        switch self {
        case .lan: 4
        case .ipv6: 3
        case .forward, .punched: 2
        case .tailnet: 1
        case .relay: 0
        }
    }

    /// Where a client's picture goes, as the Mac shows it: a client that came through the relay is wherever its direct path took it, else on the relay; one that came over the LAN is on the LAN.
    public static func picture(viaRelay: Bool, direct: PathKind?) -> PathKind {
        viaRelay ? direct ?? .relay : .lan
    }

    /// The word on the phone's chip and the Mac's badge. Product names and acronyms, the same in every language.
    public var badge: String {
        switch self {
        case .lan: "LAN"
        case .relay: "RELAY"
        case .tailnet: "Tailscale"
        case .ipv6, .forward, .punched: "P2P"
        }
    }
}
