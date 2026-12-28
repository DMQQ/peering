import Foundation
import Testing

@testable import RemoteCore

/// Factories for what tests build again and again. A new field or init parameter is added here once, with a default, instead of in every test that builds one.
extension QuicAddress {
    /// `host:port`, IPv6 unbracketed as candidates are written. A typo fails the test at the line that built it.
    static func fixture(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) -> QuicAddress {
        guard let parsed = DirectCandidates.parse(text), let address = QuicAddress(host: parsed.host, port: parsed.port) else {
            Issue.record("not an address: \(text)", sourceLocation: sourceLocation)
            return QuicAddress(storage: sockaddr_storage(), length: socklen_t(MemoryLayout<sockaddr_in6>.size))
        }
        return address
    }

    static let relayFixture = fixture("203.0.113.9:30190")
}

extension ContinuousClock.Instant {
    private static let fixtureStart = ContinuousClock.now

    /// `seconds` after a moment fixed for the run, so a test about timing is written in numbers and waits for nothing.
    static func at(_ seconds: Double) -> ContinuousClock.Instant {
        fixtureStart + .seconds(seconds)
    }
}

extension Candidate {
    static func fixture(_ text: String, _ kind: PathKind, sourceLocation: SourceLocation = #_sourceLocation) -> Candidate {
        Candidate(address: .fixture(text, sourceLocation: sourceLocation), kind: kind)
    }
}

extension QuicDirectPathPolicy {
    static func dialer(
        relay: QuicAddress = .relayFixture, startsOnRelay: Bool = true, onTailnet: Bool = false, now: ContinuousClock.Instant = .now
    ) -> QuicDirectPathPolicy {
        QuicDirectPathPolicy(role: .dialer, relay: relay, startsOnRelay: startsOnRelay, onTailnet: onTailnet, now: now)
    }

    static func listener(
        relay: QuicAddress = .relayFixture, startsOnRelay: Bool = true, onTailnet: Bool = false, now: ContinuousClock.Instant = .now
    ) -> QuicDirectPathPolicy {
        QuicDirectPathPolicy(role: .listener, relay: relay, startsOnRelay: startsOnRelay, onTailnet: onTailnet, now: now)
    }
}

extension ServerHello {
    static func fixture(
        serverID: String = "server-1", hostName: String = "Mac", protocolVersion: UInt16 = ProtocolInfo.version, alreadyPaired: Bool = true
    ) -> ServerHello {
        ServerHello(serverID: serverID, hostName: hostName, protocolVersion: protocolVersion, alreadyPaired: alreadyPaired)
    }
}
