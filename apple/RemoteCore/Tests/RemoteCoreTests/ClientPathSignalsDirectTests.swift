import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.PathSignals {
    /// A relay-dialled session whose Mac announces `route` as where it can be reached on its own network, and has been moved onto it.
    private func moveOntoDirectRoute(
        _ mac: ScriptedMac, _ session: ClientSession, _ timeline: PathSignalTimeline, _ route: DirectRoute
    ) async throws -> (relay: FakeRelay, control: MacLink) {
        let relay = try FakeRelay(forwardingTo: mac.port)
        _ = giveRelay(to: session, relay)
        let control = try await bringUpThroughRelay(mac, session, timeline)
        try #require(relay.packetsToMac > 0, "the session did not begin on the relay")
        #expect(timeline.paths.isEmpty, "a relay-dialled session starts on the relay without announcing it")

        control.send(.directCandidates, DirectCandidates(addresses: [route.address]))
        try #require(await timeline.wait(within: 20) { !$0.paths.isEmpty }, "the session never found the direct path: \(timeline.steps)")
        return (relay, control)
    }

    @Test(.enabled(if: DirectRoute.privateAddress != nil))
    func aRelaySessionThatFindsTheMacOnItsNetworkReportsTheDirectKindOnce() async throws {
        try await withPairedMac { mac, session, timeline, _ in
            let route = try #require(DirectRoute(forwardingTo: mac.port))
            let (_, control) = try await moveOntoDirectRoute(mac, session, timeline, route)
            let macSide = AnsweringMac(control, answersPings: true)
            try await Task.sleep(for: .seconds(2))

            #expect(timeline.paths == [.lan], "the move off the relay is reported once, as the direct kind: \(timeline.steps)")
            #expect(route.packetsForwarded > 0, "the picture's route never carried a packet")
            #expect(timeline.steps.contains(.init(kind: .hostAddresses([route.address]), phaseThen: .ready)))
            #expect(!macSide.frames(.ping).isEmpty)
            expectStayedReady(session, timeline)
        }
    }

    @Test(.enabled(if: DirectRoute.privateAddress != nil))
    func aDirectPathThatGoesSilentFallsBackToTheRelayWithinTheFallbackTimeAndStaysReady() async throws {
        try await withPairedMac { mac, session, timeline, _ in
            let route = try #require(DirectRoute(forwardingTo: mac.port))
            let (relay, control) = try await moveOntoDirectRoute(mac, session, timeline, route)
            let macSide = AnsweringMac(control, answersPings: true)
            try await Task.sleep(for: .seconds(1))
            try #require(timeline.paths == [.lan], "\(timeline.steps)")

            let relayPacketsBefore = relay.packetsToMac
            route.forward(false)
            let silentAt = Date()
            let fellBack = await timeline.wait(within: 8) { $0.paths == [.lan, .relay] }
            let tookSeconds = Date().timeIntervalSince(silentAt)
            #expect(fellBack, "the silent direct path was never given up: \(timeline.steps)")
            // The policy waits 1.5 s of silence and checks every quarter second; the rest is the move itself.
            #expect(tookSeconds < 6, "the fallback took \(tookSeconds) s")

            try await Task.sleep(for: .seconds(3))
            #expect(timeline.paths == [.lan, .relay], "the path flapped after falling back: \(timeline.steps)")
            #expect(relay.packetsToMac > relayPacketsBefore, "the session did not move onto the relay route")
            #expect(timeline.stalls.last != true, "the link is still shown as stalled: \(timeline.steps)")
            #expect(macSide.frames(.ping).count >= 3)
            expectStayedReady(session, timeline)
            #expect(timeline.handovers.isEmpty, "a fallback from a direct path is not a handover from the LAN")
        }
    }
}
