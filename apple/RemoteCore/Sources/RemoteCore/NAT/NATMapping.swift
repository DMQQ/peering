import Foundation

/// How this end's NAT maps an outgoing UDP socket, as two STUN servers see it. Decides which way through a NAT can work: an ``easy`` NAT keeps one public port per socket, so the port the relay saw is the port to knock on; a ``hard`` one gives each destination its own, and ``portDelta`` hints at how far apart they land.
public enum NATMapping: Sendable, Equatable {
    /// No answer from either server: UDP blocked, or the servers unreachable.
    case unknown
    /// No IPv4 route at all, as on an IPv6-only carrier.
    case noIPv4
    /// The public address is this device's own: no NAT.
    case open
    case easy
    case hard(portDelta: Int)
    /// Each server saw a different public address: a carrier pool that picks one per destination, so the address the relay saw is not the one the peer would reach, and no port guess helps.
    case addressVaries

    /// From the two servers' answers (nil where one did not answer) and this device's own addresses.
    public static func classify(answers: [(host: String, port: UInt16)?], ownAddresses: Set<String>) -> NATMapping {
        let heard = answers.compactMap { $0 }
        guard let first = heard.first else { return .unknown }
        if ownAddresses.contains(first.host) { return .open }
        guard heard.count >= 2 else { return .unknown }
        let second = heard[1]
        if first.host != second.host { return .addressVaries }
        return first.port == second.port ? .easy : .hard(portDelta: Int(second.port) - Int(first.port))
    }

    public var analyticsName: String {
        switch self {
        case .unknown: "unknown"
        case .noIPv4: "no_ipv4"
        case .open: "open"
        case .easy: "easy"
        case .hard: "hard"
        case .addressVaries: "address_varies"
        }
    }

    /// Clamped, since only small steps say anything about the NAT's port allocation.
    public var analyticsPortDelta: Int? {
        guard case .hard(let delta) = self else { return nil }
        return max(-1000, min(1000, delta))
    }

    /// Properties for an event: `nat_mapping`, and `nat_port_delta` for a hard NAT.
    public var analyticsProperties: [String: any Sendable] {
        var properties: [String: any Sendable] = ["nat_mapping": analyticsName]
        if let delta = analyticsPortDelta { properties["nat_port_delta"] = delta }
        return properties
    }
}
