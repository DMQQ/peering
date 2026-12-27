import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.Reconnect {
    /// From a phone log of 2026-12-27: a session dialled over Tailscale on cellular was carried onto the relay 1.5 s after it connected, before its first pong, while the Mac's packets were still arriving.
    @Test func aTailnetSessionWhoseFirstAnswersAreSlowIsNotCarriedOntoTheRelay() async throws {
        try await withPairedMac { mac, session, log, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            let routes = FakeRelayRoutes()
            session.relayRoutes = routes.routes { relay.session }
            session.relayAccess = RelayAccess(hostID: "paired-mac", entitlement: RelayEntitlement())
            let target = ClientSession.Target.tailnet(hostID: "paired-mac", name: "Scripted Mac", host: "127.0.0.1", port: mac.port)
            let attempt = Task { await session.connect(to: target, timeout: 10) }
            let control = try #require(await mac.nextConnection(), "the client never connected")
            try await greet(control, serverID: "paired-mac", alreadyPaired: true)
            await attempt.value
            try #require(await log.wait { $0.phases.contains(.ready) }, "the session did not reach ready: \(log.phases)")

            // The Mac's transport acknowledges every ping, so packets keep arriving, but no pong does: a path that is slow, not gone.
            let macSide = AnsweringMac(control, answersPings: false)
            try #require(await waitUntil(within: 10) { macSide.frames(.ping).count >= 3 }, "three pings never reached the Mac")
            macSide.answerPings(true)
            let answered = await waitUntil(within: 5) { session.lock.withLock { session.liveness.lastReplyAt } != nil }

            #expect(answered, "the Mac's first pong never arrived")
            #expect(routes.requests == 0, "a path that was delivering packets was taken for a dead one")
            #expect(session.lock.withLock { session.path.mover == nil }, "the session was given a mover, so it was carried")
            #expect(log.handovers.isEmpty)
            #expect(session.phase == .ready, "\(log.phases)")
        }
    }
}
