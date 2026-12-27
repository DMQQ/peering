import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.Reconnect {
    private static let access = RelayAccess(hostID: "paired-mac", entitlement: RelayEntitlement())

    private func giveRelay(to session: ClientSession, _ answer: @escaping @Sendable () throws -> RelaySession) -> FakeRelayRoutes {
        let routes = FakeRelayRoutes()
        session.relayRoutes = routes.routes(answer)
        session.relayAccess = Self.access
        return routes
    }

    @Test func aLANSessionCarriedOntoTheRelayKeepsItsHandshakeAndTheMacFollows() async throws {
        try await withPairedMac { mac, session, log, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            let routes = giveRelay(to: session) { relay.session }
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)
            session.carryOverToRelay(trigger: .networkChange)

            let followed = await log.wait(within: 10) { !$0.handovers.isEmpty }
            #expect(followed, "the move onto the relay never settled")
            let report = try #require(log.handovers.first)
            #expect(report.outcome == .followed, "\(report) \(log.phases)")
            #expect(report.trigger == .networkChange)
            #expect(!report.usedPreparedRoute)
            #expect(relay.packetsToMac > 0 && relay.packetsToPhone > 0, "the session never ran through the relay")
            #expect(routes.requests == 1)
            #expect(log.relayRemaining.contains(1_234), "the relay's remaining time was not passed on")
            #expect(session.phase == .ready)
            #expect(await mac.nextConnection(within: 1) == nil, "the move opened a second connection instead of keeping the first")
            #expect(!macSide.frames(.ping).isEmpty)
        }
    }

    @Test func aSessionDialledOverTailscaleStartsItsMoveFromTailscale() async throws {
        try await withPairedMac { mac, session, log, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            _ = giveRelay(to: session) { relay.session }
            let target = ClientSession.Target.tailnet(hostID: "paired-mac", name: "Scripted Mac", host: "127.0.0.1", port: mac.port)
            let attempt = Task { await session.connect(to: target, timeout: 10) }
            let control = try #require(await mac.nextConnection(), "the client never connected")
            try await greet(control, serverID: "paired-mac", alreadyPaired: true)
            await attempt.value
            try #require(await log.wait { $0.phases.contains(.ready) }, "the session did not reach ready: \(log.phases)")
            let macSide = AnsweringMac(control, answersPings: true)

            session.carryOverToRelay(trigger: .networkRestart)

            #expect(session.lock.withLock { session.path.reported } == .tailnet, "the move was taken to start on the LAN")
            let followed = await log.wait(within: 10) { !$0.handovers.isEmpty }
            #expect(followed, "the move onto the relay never settled")
            #expect(log.handovers.first?.outcome == .followed)
            #expect(!macSide.frames(.ping).isEmpty)
        }
    }

    @Test func aNetworkChangeWithTheMacSilentUsesTheRouteAskedForInAdvance() async throws {
        try await withPairedMac { mac, session, log, _ in
            let relay = try FakeRelay(forwardingTo: mac.port)
            let routes = giveRelay(to: session) { relay.session }
            let (control, _) = try await bringUp(mac, session, log)
            // The LAN has gone quiet: only what comes through the relay is answered.
            let macSide = AnsweringMac(control, answersPings: false)

            session.verifyStillAnswering()
            let wentThroughRelay = await waitUntil(within: 10) { relay.packetsToMac > 0 }
            #expect(wentThroughRelay, "the silent session was never carried onto the relay")
            macSide.answerPings(true)

            let settled = await log.wait(within: 10) { !$0.handovers.isEmpty }
            #expect(settled, "the move never settled: \(log.phases)")
            let report = try #require(log.handovers.first)
            #expect(report.outcome == .followed)
            #expect(report.usedPreparedRoute, "the move asked the relay again instead of using the route prepared at the first sign")
            #expect(routes.requests == 1)
            #expect(log.failure == nil)
        }
    }

    @Test func aRelayThatGivesNoRouteIsReportedAndLeavesAWorkingLANSessionAlone() async throws {
        try await withPairedMac { mac, session, log, _ in
            struct Refused: Error {}
            let routes = giveRelay(to: session) { throw Refused() }
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)

            session.carryOverToRelay(trigger: .silence)

            let settled = await log.wait(within: 5) { !$0.handovers.isEmpty }
            #expect(settled)
            #expect(log.handovers.first?.outcome == .noRoute)
            #expect(routes.requests == 1)
            try await Task.sleep(for: .seconds(2))
            #expect(session.phase == .ready, "a refused move ended a session that still worked: \(log.phases)")
            #expect(!macSide.frames(.ping).isEmpty)
        }
    }

    @Test func aRelayAllowanceSpentIsNotAskedForAgainInTheSameSession() async throws {
        try await withPairedMac { mac, session, log, _ in
            let routes = giveRelay(to: session) {
                throw RelaySignallingError.refused(code: "quotaExceeded", message: "relay allowance exhausted for this period")
            }
            let (control, _) = try await bringUp(mac, session, log)
            _ = AnsweringMac(control, answersPings: true)

            session.carryOverToRelay(trigger: .silence)
            let settled = await log.wait(within: 5) { !$0.handovers.isEmpty }
            #expect(settled)
            session.carryOverToRelay(trigger: .silence)
            session.carryOverIfSilent(silentFor: 5, now: ClientSession.monotonicNow())
            try await Task.sleep(for: .milliseconds(300))
            #expect(routes.requests == 1, "a spent allowance was asked for again")
        }
    }

    @Test func aSessionWithoutRelayAccessIsNeverCarriedAndFailsWhenTheMacStopsAnswering() async throws {
        try await withPairedMac { mac, session, log, _ in
            let routes = FakeRelayRoutes()
            session.relayRoutes = routes.routes { throw TestSetupError("no route should be asked for") }
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: false)

            session.verifyStillAnswering()
            let failed = await log.wait(within: 8) { $0.failure != nil }
            #expect(failed)
            #expect(routes.requests == 0)
            #expect(log.handovers.isEmpty)
            #expect(!macSide.frames(.ping).isEmpty, "the phone gave up without asking")
        }
    }
}
