public enum ConnectTarget: Sendable {
    case discovered(DiscoveredHost)
    case address(host: String, port: UInt16)
    /// A previously paired Mac reached through `peeringd` by stable device ID, with the entitlement (see ``RelayEntitlement``).
    case relay(hostID: String, name: String, entitlement: RelayEntitlement)

    /// A Mac never paired with, dialled by an ID typed or scanned. A separate case because the difference is a permission: ``relay(hostID:name:entitlement:)`` is refused with no stored pin. The ID is an address, not a credential; authentication is still the six digits.
    case relayPairing(hostID: String, name: String, entitlement: RelayEntitlement)

    /// A paired Mac dialled straight at its Tailscale address, no relay, with its pin required. The address is one the Mac announced in an earlier session.
    case tailnet(hostID: String, name: String, host: String, port: UInt16)

    public var displayName: String {
        switch self {
        case .discovered(let host): return host.name
        case .address(let host, let port): return "\(host):\(port)"
        case .relay(_, let name, _), .relayPairing(_, let name, _), .tailnet(_, let name, _, _): return name
        }
    }

    /// The Mac's device ID for targets that name one, `nil` for a literal address. The reconnect ladder reads it to tell whether it is redialling the same Mac.
    public var hostID: String? {
        switch self {
        case .discovered(let host): return host.id
        case .relay(let hostID, _, _), .relayPairing(let hostID, _, _), .tailnet(let hostID, _, _, _): return hostID
        case .address: return nil
        }
    }

    /// The path a session dialled this way is on before anything moves it.
    var pathKind: PathKind {
        switch self {
        case .discovered: return .lan
        case .relay, .relayPairing: return .relay
        case .tailnet: return .tailnet
        case .address(let host, _): return AddressScope.isInTailnetRange(host) ? .tailnet : .punched
        }
    }

    /// A relayed dial asks the relay for a tunnel before it opens a socket; the others open the socket directly.
    var firstDialStep: ClientLifecycle.DialStep {
        switch self {
        case .relay, .relayPairing: return .askingRelay
        case .discovered, .address, .tailnet: return .opening
        }
    }

    var isFirstPairing: Bool {
        if case .relayPairing = self { return true }
        return false
    }
}
