import Foundation
import RemoteCore

/// Where one session is: how it was dialled, which is what the relay meters, and where its picture flows now, which is what the screen shows. Two facts, kept apart: a relayed QUIC session that moved onto the LAN still costs relay time until the relay stops splicing it, and it is on the LAN all the same.
public struct SessionPath: Sendable, Equatable {
    public var dialled: ConnectionPath
    /// The last path the connection reported moving to; nil until it has moved.
    public var moved: PathKind?

    public init(dialled: ConnectionPath, moved: PathKind? = nil) {
        self.dialled = dialled
        self.moved = moved
    }

    /// Where the picture flows now.
    public var current: PathKind { moved ?? dialled.pathKind }

    public var isOnLAN: Bool { current == .lan }

    /// Whether a network change leaves this session where it is. With Wi-Fi and cable unchanged nothing under a direct or LAN session moved, and restarting one carries it through the metered relay; one on the relay knocks again.
    public func staysThroughNetworkChange(lanLeftAlone: Bool) -> Bool {
        lanLeftAlone && (isOnLAN || (dialled == .direct && current != .relay))
    }

    /// Whether the picture went around the relay at any point it was reported, for the session's history.
    public var usedDirectPath: Bool { moved.map { $0 != .relay } ?? false }

    /// The chip: the dialled route, and where the picture went when that differs. On a LAN the picture already goes direct.
    public var chipTitle: String {
        if current == .lan || (dialled == .direct && current == .tailnet) { return current.badge }
        guard dialled == .relay, current != .relay else { return dialled.rawValue }
        return "\(dialled.rawValue)·\(current.badge)"
    }

    /// For the diagnostics export.
    public var diagnosticsName: String {
        switch current {
        case .lan: "LAN"
        case .relay: "relay"
        case .tailnet: "Tailscale"
        case .ipv6: "direct over IPv6 (peer to peer)"
        case .forward: "direct through the Mac's router forward (peer to peer)"
        case .punched: "direct through a punched IPv4 mapping (peer to peer)"
        }
    }
}

extension ConnectionPath {
    /// The path a session dialled this way is on before anything moves it.
    public var pathKind: PathKind {
        switch self {
        case .lan: .lan
        case .relay: .relay
        case .direct: .punched
        }
    }
}
