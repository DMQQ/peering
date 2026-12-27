import Foundation
import Testing

@testable import RemoteCore

/// Counts the peer-address questions a mover asks the relay: only a mover that is done waiting for its relay path asks.
private final class CountingPeerLink: RelayPeerLink, @unchecked Sendable {
    /// Guards `asks`.
    private let lock = NSLock()
    private var asks = 0
    var questions: Int { lock.withLock { asks } }

    func send(_ message: RelayClientMessage) async throws {
        if case .requestPeerAddress = message { lock.withLock { asks += 1 } }
    }
    func receive() async throws -> RelayServerMessage { .error(code: "peerAddressUnknown", message: "") }
    func cancel() {}
}

/// Hands out relay routes like ``FakeRelayRoutes`` and keeps the lookup link of each mover the session starts, in order.
private final class MoverRoutes: @unchecked Sendable {
    /// Guards `links`.
    private let lock = NSLock()
    private var links: [CountingPeerLink] = []
    let routes = FakeRelayRoutes()

    var moverLinks: [CountingPeerLink] { lock.withLock { links } }

    func relayRoutes(_ answer: @escaping @Sendable () throws -> RelaySession) -> RelayRoutes {
        let base = routes.routes(answer)
        return RelayRoutes(requestSession: base.requestSession, peerLookup: { [self] in
            let link = CountingPeerLink()
            lock.withLock { links.append(link) }
            return RelayPeerLookup(open: { link })
        })
    }
}

extension ClientPairingTests.Reconnect {
    private static let access = RelayAccess(hostID: "paired-mac", entitlement: RelayEntitlement())

    private func carryAgainAndSettle(
        _ session: ClientSession, _ relay: FakeRelay, _ macSide: AnsweringMac, _ log: SessionLog, _ lookups: MoverRoutes
    ) async throws {
        let first = try #require(session.lock.withLock { session.path.mover })
        let idle = await waitUntil(within: 5) { session.lock.withLock { !session.relayMove.isCarryingOver } }
        try #require(idle, "the first move never finished")

        session.carryOverToRelay(trigger: nil)
        let replaced = await waitUntil(within: 5) { session.lock.withLock { session.path.mover } !== first }
        try #require(replaced, "the route renewal never started a new mover")
        let second = try #require(session.lock.withLock { session.path.mover })

        // Moving to the relay is only allowed six seconds, so a mover still waiting after three has stopped believing the path will validate.
        let settled = await waitUntil(within: 3) { !second.isMovingToRelay }
        #expect(settled, "the second mover is still waiting for a relay path that was already validated")
        let asked = await waitUntil(within: 5) { lookups.moverLinks.last?.questions ?? 0 > 0 }
        #expect(asked, "the second mover never went back to looking for a direct path")

        let before = session.lock.withLock { session.liveness.lastReplyAt }
        let packetsBefore = relay.packetsToPhone
        let pingsBefore = macSide.frames(.ping).count
        session.sendPing()
        let answered = await waitUntil(within: 5) { (session.lock.withLock { session.liveness.lastReplyAt } ?? 0) > (before ?? 0) }
        #expect(answered, "a ping after the second move was not answered")
        #expect(relay.packetsToPhone > packetsBefore, "the answer did not come through the relay")
        #expect(macSide.frames(.ping).count > pingsBefore, "the ping never reached the Mac")
        #expect(session.phase == .ready, "\(log.phases)")
        #expect(log.failure == nil)
    }

    @Test func aSessionCarriedOntoTheRelayTwiceSettlesItsSecondMover() async throws {
        try await withPairedMac { mac, session, log, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            let lookups = MoverRoutes()
            session.relayRoutes = lookups.relayRoutes { relay.session }
            session.relayAccess = Self.access
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)

            session.carryOverToRelay(trigger: .networkChange)
            let followed = await log.wait(within: 10) { !$0.handovers.isEmpty }
            try #require(followed, "the first move never settled: \(log.phases)")
            try await carryAgainAndSettle(session, relay, macSide, log, lookups)
            #expect(lookups.routes.requests == 2)
            #expect(await mac.nextConnection(within: 1) == nil, "a move opened a second connection on the Mac")
        }
    }

    @Test func aSessionDialledThroughTheRelayAndGivenANewRouteSettlesItsMover() async throws {
        try await withPairedMac { mac, session, log, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            let lookups = MoverRoutes()
            session.relayRoutes = lookups.relayRoutes { relay.session }
            session.relayAccess = Self.access
            let attempt = Task { await session.connect(to: .relay(hostID: "paired-mac", name: "Scripted Mac", entitlement: RelayEntitlement()), timeout: 10) }
            let control = try #require(await mac.nextConnection(), "the client never connected through the relay")
            _ = try await greet(control, serverID: "paired-mac", alreadyPaired: true)
            await attempt.value
            try #require(await log.wait { $0.isReady }, "the relay-dialled session did not reach ready: \(log.phases)")
            #expect(relay.packetsToMac > 0, "the session did not begin on the relay")
            let macSide = AnsweringMac(control, answersPings: true)

            try await carryAgainAndSettle(session, relay, macSide, log, lookups)
            #expect(lookups.routes.requests == 2, "the dial and the renewal each ask for a route")
            #expect(await mac.nextConnection(within: 1) == nil, "the renewal opened a second connection on the Mac")
        }
    }
}
