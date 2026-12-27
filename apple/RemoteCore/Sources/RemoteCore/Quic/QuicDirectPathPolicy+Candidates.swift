import Foundation

/// What the policy is told about where the peer can be reached: by the relay, by the peer's own announcement, and by the mover it replaces.
extension QuicDirectPathPolicy {
    /// The relay's answer to where the peer is: nil when it has not heard from it yet.
    public mutating func peerAddressAnswered(_ address: QuicAddress?) -> [Action] {
        guard direct == nil else { return [] }
        if let address, address != candidate, !hurried {
            hurried = true
            schedule.hurry()
        }
        candidate = address
        return [.report(address.map { .probing(peer: Self.text($0)) } ?? .noAddress)]
    }

    /// The Mac's public address as last heard from the relay, for a mover that replaces this one.
    public var lastKnownPeer: QuicAddress? { candidate }

    /// A public address learnt by an earlier mover, tried before the relay has answered.
    public mutating func remember(peer: QuicAddress) {
        guard direct == nil, candidate == nil else { return }
        candidate = peer
    }

    /// The peer's announcement, which replaces the last one: it is sent again when the peer's network changes.
    public mutating func announcedAddresses(_ addresses: [QuicAddress]) {
        // A handful: each is probed every round, and a list from the peer must not turn this end into a scanner.
        var forwardSeen = false
        let next = Array(addresses.compactMap { Candidate.announced($0, onTailnet: onTailnet) }.filter { candidate in
            guard candidate.kind == .forward else { return true }
            // One only, the router's forward: any more would let a peer aim this end's echoes at strangers.
            defer { forwardSeen = true }
            return !forwardSeen
        }.prefix(Self.announcedLimit))
        // An address that arrives after the fast rounds are spent would otherwise wait for the slow schedule.
        if direct == nil, !Set(next).isSubset(of: Set(announced)) { schedule.hurry() }
        announced = next
    }
}
