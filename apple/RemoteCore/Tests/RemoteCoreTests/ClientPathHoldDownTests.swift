import Foundation
import Testing

@testable import RemoteCore

/// The path changes of a phone log of 2026-12-27, where one connection went tailnet, relay, forward inside two seconds and was then redialled.
extension ClientPairingTests.PathSignals {
    /// The Mac's address on its own network, told to a session that has no mover yet and kept for the one a carry-over starts.
    private func announce(_ route: DirectRoute, on control: MacLink, _ timeline: PathSignalTimeline) async throws {
        control.send(.directCandidates, DirectCandidates(addresses: [route.address]))
        let heard = await timeline.wait { $0.steps.contains(.init(kind: .hostAddresses([route.address]), phaseThen: .ready)) }
        try #require(heard, "the Mac's address never reached the session: \(timeline.steps)")
    }

    @Test(.enabled(if: DirectRoute.privateAddress != nil))
    func aSessionOnTheRelayStaysThereWhenTheDirectPathAnswersClearlySlower() async throws {
        try await withPairedMac { mac, session, timeline, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            _ = giveRelay(to: session, relay)
            let slow = try #require(DirectRoute(forwardingTo: mac.port, delayMilliseconds: 250))
            let control = try await bringUpOnLAN(mac, session, timeline)
            let macSide = AnsweringMac(control, answersPings: true)
            try await announce(slow, on: control, timeline)

            session.carryOverToRelay(trigger: .networkRestart)
            try #require(await timeline.wait { $0.paths.first == .relay && !$0.handovers.isEmpty }, "steps: \(timeline.steps)")
            // Every question the mover asks the slow route is answered, half a second later. One answer used to be enough to move.
            try #require(await waitUntil(within: 15) { slow.packetsForwarded >= 8 }, "the slow route was never asked")

            #expect(timeline.paths == [.relay], "the session left the relay for a path that answers slower: \(timeline.steps)")
            #expect(!macSide.frames(.ping).isEmpty)
            expectStayedReady(session, timeline)
        }
    }

    @Test(.enabled(if: DirectRoute.privateAddress != nil))
    func aSessionCarriedOntoTheRelayByASilenceLeavesItOnlyOnceADirectPathHasKeptAnswering() async throws {
        try await withPairedMac { mac, session, timeline, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            _ = giveRelay(to: session, relay)
            let route = try #require(DirectRoute(forwardingTo: mac.port))
            let control = try await bringUpOnLAN(mac, session, timeline)
            let macSide = AnsweringMac(control, answersPings: true)
            try await announce(route, on: control, timeline)

            session.carryOverToRelay(trigger: .silence)
            try #require(await timeline.wait { $0.paths.first == .relay && !$0.handovers.isEmpty }, "steps: \(timeline.steps)")
            // Six questions are over a second of answers; the first one used to move the connection.
            try #require(await waitUntil(within: 15) { route.packetsForwarded >= 6 }, "the direct route was never asked")
            #expect(timeline.paths == [.relay], "the session left the relay inside its hold-down: \(timeline.steps)")

            let moved = await timeline.wait(within: 20) { $0.paths == [.relay, .lan] }
            #expect(moved, "a direct path that kept answering was never taken: \(timeline.steps)")
            #expect(!macSide.frames(.ping).isEmpty)
            expectStayedReady(session, timeline)
        }
    }

    @Test func aPathThatDeliversNothingIsLeftForTheRelayWithinAFewSeconds() async throws {
        try await withPairedMac { mac, session, timeline, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            _ = giveRelay(to: session, relay)
            let lan = try #require(DirectRoute(forwardingTo: mac.port, host: "127.0.0.1"))
            let control = try await bringUpOnLAN(mac, session, timeline, through: lan.port)
            let macSide = AnsweringMac(control, answersPings: true)
            try #require(await waitUntil(within: 5) { session.lock.withLock { session.liveness.lastReplyAt } != nil }, "the Mac never answered on the LAN")

            lan.forward(false)
            let wentDarkAt = ClientSession.monotonicNow()
            let carried = await timeline.wait(within: 10) { $0.paths == [.relay] && $0.handovers == [.followed] }
            let tookSeconds = ClientSession.monotonicNow() - wentDarkAt

            #expect(carried, "the dead path was never left: \(timeline.steps)")
            #expect(tookSeconds < 6, "leaving a dead path took \(tookSeconds) s")
            #expect(relay.packetsToMac > 0, "the session did not move onto the relay route")
            #expect(!macSide.frames(.ping).isEmpty)
            expectStayedReady(session, timeline)
        }
    }

    @Test(.enabled(if: DirectRoute.privateAddress != nil))
    func aSecondMoveBeforeTheMacAnswersTheFirstDoesNotEndTheSession() async throws {
        try await withPairedMac { mac, session, timeline, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            _ = giveRelay(to: session, relay)
            let route = try #require(DirectRoute(forwardingTo: mac.port))
            let control = try await bringUpOnLAN(mac, session, timeline)
            // The Mac's packets arrive on every path, its pongs on none: the first seconds of a path that loses what it carries.
            let macSide = AnsweringMac(control, answersPings: false)
            try await announce(route, on: control, timeline)

            session.carryOverToRelay(trigger: .networkRestart)
            try #require(await timeline.wait(within: 15) { $0.paths == [.relay, .lan] }, "the session never made its second move: \(timeline.steps)")
            let movedAt = ClientSession.monotonicNow()
            // The wait for the relay's answer, 1.2 s, used to run on from the second move and end the session here.
            try #require(await waitUntil(within: 10) { ClientSession.monotonicNow() - movedAt >= 1.7 })
            #expect(session.phase == .ready, "the session was ended while its transport delivered packets: \(timeline.steps)")

            macSide.answerPings(true)
            let followed = await timeline.wait { $0.handovers == [.followed] }
            #expect(followed, "the move was never reported as followed: \(timeline.steps)")
            expectStayedReady(session, timeline)
        }
    }
}
