import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.PathSignals {
    /// From the first lost packet to the end of the session. The picture is frozen all that time, and only the redial after it cures that.
    private static let limit: Duration = .seconds(11)

    private func timeToFail(of session: ClientSession, _ timeline: PathSignalTimeline) async -> Duration? {
        let start = ContinuousClock.now
        let ended = await timeline.wait(within: 40) { $0.phases.contains { if case .failed = $0 { true } else { false } } }
        return ended ? ContinuousClock.now - start : nil
    }

    /// The Mac slept or lost its network: neither the LAN nor the relay reaches it, though the relay itself answers.
    @Test func aMacGoneFromEveryPathIsGivenUpInTime() async throws {
        try await withPairedMac { mac, session, timeline, _ in
            let lan = try #require(DirectRoute(forwardingTo: mac.port, host: "127.0.0.1"))
            let relay = try FakeRelay(forwardingTo: mac.port, forwards: false)
            _ = giveRelay(to: session, relay)
            let macSide = AnsweringMac(try await bringUpOnLAN(mac, session, timeline, through: lan.port), answersPings: true)
            try #require(await waitUntil(within: 5) { !macSide.frames(.ping).isEmpty })
            lan.forward(false)
            let waited = await timeToFail(of: session, timeline)
            #expect(try #require(waited) < Self.limit)
            #expect(timeline.stalls == [true], "the notice went away though nothing had answered: \(timeline.steps)")
        }
    }

    @Test func aMacGoneWhileTheRelayServiceIsSilentIsGivenUpInTime() async throws {
        try await withPairedMac { mac, session, timeline, _ in
            let lan = try #require(DirectRoute(forwardingTo: mac.port, host: "127.0.0.1"))
            session.relayRoutes = RelayRoutes(
                requestSession: { _, _, _, _ in
                    try await Task.sleep(for: .seconds(60))
                    throw TestSetupError("nobody waits this long")
                },
                peerLookup: { RelayPeerLookup(open: { PeerUnknownLink() }) }
            )
            session.relayAccess = Self.access
            let macSide = AnsweringMac(try await bringUpOnLAN(mac, session, timeline, through: lan.port), answersPings: true)
            try #require(await waitUntil(within: 5) { !macSide.frames(.ping).isEmpty })
            lan.forward(false)
            let waited = await timeToFail(of: session, timeline)
            #expect(try #require(waited) < Self.limit)
            #expect(timeline.stalls == [true], "the notice went away though nothing had answered: \(timeline.steps)")
        }
    }
}
