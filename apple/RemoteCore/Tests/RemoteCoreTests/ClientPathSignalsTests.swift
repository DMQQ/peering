import Foundation
import Network
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("The path signals a session gives the app")
    struct PathSignals {
        static let hostID = "paired-mac"
        static let access = RelayAccess(hostID: hostID, entitlement: RelayEntitlement())

        func withPairedMac(
            _ body: (ScriptedMac, ClientSession, PathSignalTimeline, SelfSignedIdentity) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }

            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")
                let mac = try ScriptedMac(identity: macIdentity)
                defer { mac.stop() }

                let timeline = PathSignalTimeline()
                let session = ClientSession(
                    identity: client,
                    clientID: "phone-1",
                    clientName: "Test iPhone",
                    pins: pins.store,
                    onEvent: { timeline.record($0) }
                )
                timeline.watch(session)
                defer { session.disconnect() }

                try await body(mac, session, timeline, macIdentity)
            }
        }

        /// `port` is where the session dials when something stands between it and the Mac.
        func bringUpOnLAN(_ mac: ScriptedMac, _ session: ClientSession, _ timeline: PathSignalTimeline, through port: UInt16? = nil) async throws -> MacLink {
            guard let port = NWEndpoint.Port(rawValue: port ?? mac.port) else { throw TestSetupError("\(port ?? mac.port) is not a usable port") }
            let target = ClientSession.Target.discovered(DiscoveredHost(
                id: Self.hostID,
                name: "Scripted Mac",
                endpoint: .hostPort(host: "127.0.0.1", port: port),
                protocolVersion: ProtocolInfo.version,
                interfaceCount: 1
            ))
            let attempt = Task { await session.connect(to: target, timeout: 10) }
            let control = try #require(await mac.nextConnection(), "the client never connected")
            try await greet(control, serverID: Self.hostID, alreadyPaired: true)
            await attempt.value
            try #require(await timeline.wait { $0.phases.contains(.ready) }, "the session did not reach ready: \(timeline.phases)")
            return control
        }

        func bringUpThroughRelay(_ mac: ScriptedMac, _ session: ClientSession, _ timeline: PathSignalTimeline) async throws -> MacLink {
            let target = ClientSession.Target.relay(hostID: Self.hostID, name: "Scripted Mac", entitlement: RelayEntitlement())
            let attempt = Task { await session.connect(to: target, timeout: 10) }
            let control = try #require(await mac.nextConnection(), "the client never connected through the relay")
            try await greet(control, serverID: Self.hostID, alreadyPaired: true)
            await attempt.value
            try #require(await timeline.wait { $0.phases.contains(.ready) }, "the relay-dialled session did not reach ready: \(timeline.phases)")
            return control
        }

        func giveRelay(to session: ClientSession, _ relay: FakeRelay) -> FakeRelayRoutes {
            let routes = FakeRelayRoutes()
            session.relayRoutes = routes.routes { relay.session }
            session.relayAccess = Self.access
            return routes
        }

        /// The session never left ready, and every path change arrived while it was ready.
        func expectStayedReady(_ session: ClientSession, _ timeline: PathSignalTimeline, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(session.phase == .ready, "\(timeline.steps)", sourceLocation: sourceLocation)
            #expect(timeline.phases == [.connecting, .handshaking, .ready], "phases: \(timeline.phases)", sourceLocation: sourceLocation)
            #expect(timeline.phasesAtPathChanges.allSatisfy { $0 == .ready }, "a path change arrived outside ready: \(timeline.steps)", sourceLocation: sourceLocation)
        }

        @Test func aLANSessionCarriedOntoTheRelayReportsTheRelayOnceAndStaysReady() async throws {
            try await withPairedMac { mac, session, timeline, _ in
                let relay = try FakeRelay(forwardingTo: mac.port)
                _ = giveRelay(to: session, relay)
                let control = try await bringUpOnLAN(mac, session, timeline)
                let macSide = AnsweringMac(control, answersPings: true)
                #expect(timeline.paths.isEmpty, "a session on the LAN reports no path change until it moves: the dialled LAN is the app's own record")

                session.carryOverToRelay(trigger: .networkChange)
                try #require(await timeline.wait { $0.paths == [.relay] && !$0.handovers.isEmpty }, "steps: \(timeline.steps)")
                // Long enough for a second report to arrive if the mover were to give one.
                try await Task.sleep(for: .seconds(2))

                #expect(timeline.paths == [.relay], "the carry-over must report the relay exactly once: \(timeline.steps)")
                #expect(timeline.handovers == [.followed])
                #expect(!macSide.frames(.ping).isEmpty)
                expectStayedReady(session, timeline)
            }
        }

        @Test func aSessionCarriedOntoTheRelayASecondTimeReportsNoSecondPathChange() async throws {
            try await withPairedMac { mac, session, timeline, _ in
                let relay = try FakeRelay(forwardingTo: mac.port)
                let routes = giveRelay(to: session, relay)
                let control = try await bringUpOnLAN(mac, session, timeline)
                let macSide = AnsweringMac(control, answersPings: true)

                session.carryOverToRelay(trigger: .networkChange)
                try #require(await timeline.wait { $0.paths == [.relay] && !$0.handovers.isEmpty }, "steps: \(timeline.steps)")
                let first = try #require(session.lock.withLock { session.path.mover })
                try #require(await waitUntil(within: 5) { session.lock.withLock { !session.relayMove.isCarryingOver } }, "the first move never finished")
                let stepsBefore = timeline.steps.count

                // A renewal of the route, as the mover asks for one when its relay path fails: the same session, the same place.
                session.carryOverToRelay(trigger: nil)
                try #require(await waitUntil(within: 5) { session.lock.withLock { session.path.mover } !== first }, "the renewal never started a new mover")
                let second = try #require(session.lock.withLock { session.path.mover })
                try #require(await waitUntil(within: 5) { !second.isMovingToRelay }, "the second mover never settled")
                try await Task.sleep(for: .seconds(2))

                #expect(routes.requests == 2)
                #expect(timeline.paths == [.relay], "the renewal split the path record: \(timeline.steps)")
                #expect(timeline.steps.count == stepsBefore, "the renewal told the app something: \(timeline.steps.dropFirst(stepsBefore))")
                #expect(timeline.handovers == [.followed], "a renewal is not a second handover")
                #expect(macSide.frames(.ping).count >= 2)
                expectStayedReady(session, timeline)
            }
        }
    }
}
