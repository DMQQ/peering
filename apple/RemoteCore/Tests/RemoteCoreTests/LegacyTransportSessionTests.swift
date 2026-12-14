import Foundation
import Network
import Testing

@testable import RemoteCore

private final class EventTape: @unchecked Sendable {
    /// Guards `events`.
    private let lock = NSLock()
    private var events: [ClientSession.Event] = []

    func record(_ event: ClientSession.Event) { lock.withLock { events.append(event) } }

    func matching<T>(_ pick: (ClientSession.Event) -> T?) -> [T] {
        lock.withLock { events.compactMap(pick) }
    }

    var clipboards: [ClipboardPayload] { matching { if case .clipboard(let payload) = $0 { return payload } else { return nil } } }
    var videoConfigs: [VideoStreamConfig] { matching { if case .video(.config(let config)) = $0 { return config } else { return nil } } }
    var videoFrames: [EncodedVideoFrame] { matching { if case .video(.frame(let frame)) = $0 { return frame } else { return nil } } }
    var videoEnds: [String] { matching { if case .video(.ended(let reason)) = $0 { return reason } else { return nil } } }
    var audioConfigs: [AudioStreamConfig] { matching { if case .audio(.config(let config)) = $0 { return config } else { return nil } } }
    var audioFrames: [EncodedAudioFrame] { matching { if case .audio(.frame(let frame)) = $0 { return frame } else { return nil } } }
    var handovers: [HandoverReport] { matching { if case .handover(let report) = $0 { return report } else { return nil } } }
    var isReady: Bool { !matching { if case .phase(.ready) = $0 { return true } else { return nil } }.isEmpty }

    func wait(within seconds: TimeInterval = 10, until condition: () -> Bool) async -> Bool {
        await waitUntil(within: seconds, condition)
    }
}

private let hostID = "paired-mac"

private func withReadyMac(
    arranging: (ScriptedMac, ClientSession) throws -> Void = { _, _ in },
    _ body: (ScriptedMac, MacLink, ClientSession, EventTape) async throws -> Void
) async throws {
    let pins = TestPins()
    defer { pins.destroy() }
    try await withTestEnds { client, macIdentity in
        #expect(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")
        let mac = try ScriptedMac(identity: macIdentity)
        defer { mac.stop() }
        let tape = EventTape()
        let session = ClientSession(
            identity: client, clientID: "phone-1", clientName: "Test iPhone",
            pins: pins.store, onEvent: { tape.record($0) }
        )
        defer { session.disconnect() }
        try arranging(mac, session)

        let port = try #require(NWEndpoint.Port(rawValue: mac.port))
        let target = ClientSession.Target.discovered(DiscoveredHost(
            id: hostID, name: "Scripted Mac",
            endpoint: .hostPort(host: "127.0.0.1", port: port),
            protocolVersion: ProtocolInfo.version, interfaceCount: 1
        ))
        let attempt = Task { await session.connect(to: target, timeout: 10) }
        let control = try #require(await mac.nextConnection(), "the client never connected")
        _ = try await greet(control, serverID: hostID, alreadyPaired: true)
        await attempt.value
        let ready = await tape.wait { tape.isReady }
        try #require(ready, "the session did not reach ready")
        try await body(mac, control, session, tape)
    }
}

extension ClientPairingTests {
    @Suite("What the Mac sends once a session is up")
    struct MacSendsToReadySession {
        @Test func aClipboardTheMacSendsReachesTheApp() async throws {
            try await withReadyMac { _, control, _, tape in
                control.send(.clipboardContent, ClipboardPayload(kind: .text, text: "copied on the Mac"))

                let arrived = await tape.wait { !tape.clipboards.isEmpty }
                #expect(arrived)
                #expect(tape.clipboards.first == ClipboardPayload(kind: .text, text: "copied on the Mac"))
            }
        }

        @Test func aClipboardNobodyCanReadIsDroppedAndTheSessionCarriesOn() async throws {
            try await withReadyMac { _, control, session, tape in
                control.send(Frame(kind: .clipboardContent, payload: Data("not json".utf8)))
                control.send(.clipboardContent, ClipboardPayload(kind: .text, text: "after"))

                let arrived = await tape.wait { !tape.clipboards.isEmpty }
                #expect(arrived)
                #expect(tape.clipboards.map(\.text) == ["after"])
                #expect(session.phase == .ready)
            }
        }

        @Test func aVideoDescriptionAndItsPicturesReachTheApp() async throws {
            try await withReadyMac { _, control, _, tape in
                let config = VideoStreamConfig(
                    sourceID: "display:1", codec: .h264, pixelWidth: 640, pixelHeight: 480,
                    parameterSets: [Data([1, 2, 3]), Data([4, 5])]
                )
                let picture = EncodedVideoFrame(
                    isKeyframe: true, pixelWidth: 640, pixelHeight: 480,
                    presentationTime: VideoTimestamp(value: 90, timescale: 90), data: Data([9, 8, 7])
                )
                control.send(.videoConfig, config)
                control.send(Frame(kind: .videoFrame, payload: picture.encoded()))

                let arrived = await tape.wait { !tape.videoConfigs.isEmpty && !tape.videoFrames.isEmpty }
                #expect(arrived)
                #expect(tape.videoConfigs == [config])
                #expect(tape.videoFrames == [picture])
            }
        }

        @Test func aVideoDescriptionOrPictureThatCannotBeReadIsDroppedWithoutEndingTheSession() async throws {
            try await withReadyMac { _, control, session, tape in
                control.send(Frame(kind: .videoConfig, payload: Data("junk".utf8)))
                control.send(Frame(kind: .videoFrame, payload: Data([1, 2, 3])))
                let marker = ClipboardPayload(kind: .text, text: "marker")
                control.send(.clipboardContent, marker)

                let arrived = await tape.wait { !tape.clipboards.isEmpty }
                #expect(arrived)
                #expect(tape.videoConfigs.isEmpty)
                #expect(tape.videoFrames.isEmpty)
                #expect(tape.videoEnds.isEmpty)
                #expect(session.phase == .ready)
            }
        }

        @Test func soundAndItsDescriptionReachTheApp() async throws {
            try await withReadyMac { _, control, _, tape in
                let config = AudioStreamConfig(codec: .pcmFloat32, sampleRate: 48_000, channelCount: 2)
                let sound = EncodedAudioFrame(
                    sampleCount: 2, channelCount: 2,
                    presentationTime: VideoTimestamp(value: 480, timescale: 48_000),
                    samples: Data(count: 16)
                )
                control.send(.audioConfig, config)
                control.send(Frame(kind: .audioFrame, payload: sound.encoded()))

                let arrived = await tape.wait { !tape.audioConfigs.isEmpty && !tape.audioFrames.isEmpty }
                #expect(arrived)
                #expect(tape.audioConfigs == [config])
                #expect(tape.audioFrames == [sound])
            }
        }

        @Test func soundThatCannotBeReadIsDroppedAndTheSessionCarriesOn() async throws {
            try await withReadyMac { _, control, session, tape in
                control.send(Frame(kind: .audioConfig, payload: Data("junk".utf8)))
                control.send(Frame(kind: .audioFrame, payload: Data([1])))
                control.send(.clipboardContent, ClipboardPayload(kind: .text, text: "marker"))

                let arrived = await tape.wait { !tape.clipboards.isEmpty }
                #expect(arrived)
                #expect(tape.audioConfigs.isEmpty)
                #expect(tape.audioFrames.isEmpty)
                #expect(session.phase == .ready)
            }
        }
    }

    @Suite("A change of network under a LAN session")
    struct NetworkRestart {
        private func giveRelay(
            to session: ClientSession, from mac: ScriptedMac, routes: FakeRelayRoutes, keep: Keeper
        ) throws {
            let relay = try FakeRelay(forwardingTo: mac.port)
            keep.relay = relay
            session.relayRoutes = routes.routes { relay.session }
            session.relayAccess = RelayAccess(hostID: hostID, entitlement: RelayEntitlement())
        }

        private final class Keeper: @unchecked Sendable { var relay: FakeRelay? }

        @Test func aRestartCarriesALANSessionOntoTheRelayAndReportsItAsARestart() async throws {
            let routes = FakeRelayRoutes()
            let keeper = Keeper()
            try await withReadyMac(arranging: { mac, session in
                try giveRelay(to: session, from: mac, routes: routes, keep: keeper)
            }) { _, control, session, tape in
                let macSide = AnsweringMac(control, answersPings: true)

                session.restartDirectPath()

                let settled = await tape.wait { !tape.handovers.isEmpty }
                #expect(settled, "the restart never carried the session onto the relay")
                let report = try #require(tape.handovers.first)
                #expect(report.trigger == .networkRestart)
                #expect(report.outcome == .followed, "\(report)")
                #expect(routes.requests == 1)
                #expect((keeper.relay?.packetsToMac ?? 0) > 0)
                #expect(session.phase == .ready)
                #expect(!macSide.frames(.ping).isEmpty)
            }
        }

        @Test func aRestartWithoutRelayAccessLeavesTheLANSessionAlone() async throws {
            try await withReadyMac { _, control, session, tape in
                let macSide = AnsweringMac(control, answersPings: true)

                session.restartDirectPath()
                try await Task.sleep(for: .milliseconds(300))

                #expect(tape.handovers.isEmpty)
                #expect(session.phase == .ready)
                #expect(session.isOnQuic)
                _ = macSide
            }
        }

        @Test func aRestartOnASessionThatIsNotUpAsksTheRelayForNothing() async throws {
            let routes = FakeRelayRoutes()
            try await withTestEnds { client, _ in
                let session = ClientSession(
                    identity: client, clientID: "phone-1", clientName: "Test iPhone",
                    pins: TestPins().store, onEvent: { _ in }
                )
                session.relayRoutes = routes.routes { throw TestSetupError("no route should be asked for") }
                session.relayAccess = RelayAccess(hostID: hostID, entitlement: RelayEntitlement())

                session.restartDirectPath()
                try await Task.sleep(for: .milliseconds(200))

                #expect(routes.requests == 0)
            }
        }
    }
}
