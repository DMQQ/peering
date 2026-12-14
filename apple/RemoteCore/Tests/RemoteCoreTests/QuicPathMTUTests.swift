import Foundation
import Network
import Testing

@testable import RemoteCore

private final class PathTape: @unchecked Sendable {
    /// Guards `events`.
    private let lock = NSLock()
    private var events: [ClientSession.Event] = []

    func record(_ event: ClientSession.Event) { lock.withLock { events.append(event) } }

    private func matching<T>(_ pick: (ClientSession.Event) -> T?) -> [T] { lock.withLock { events.compactMap(pick) } }

    var clipboards: [ClipboardPayload] { matching { if case .clipboard(let payload) = $0 { return payload } else { return nil } } }
    var pictures: [EncodedVideoFrame] { matching { if case .video(.frame(let frame)) = $0 { return frame } else { return nil } } }
    var pongs: Int { matching { if case .latency = $0 { return true } else { return nil } }.count }
    var isReady: Bool { !matching { if case .phase(.ready) = $0 { return true } else { return nil } }.isEmpty }
    var hasFailed: Bool { !matching { if case .phase(.failed) = $0 { return true } else { return nil } }.isEmpty }
}

private let hostID = "paired-mac"

/// A real ``ClientSession`` that reaches the scripted Mac through a hop dropping every datagram over `limit` bytes, and is ready before `body` runs.
private func withSessionThroughHop(
    limit: Int,
    _ body: (PacketSizeHop, MacLink, AnsweringMac, ClientSession, PathTape) async throws -> Void
) async throws {
    let pins = TestPins()
    defer { pins.destroy() }
    try await withTestEnds { client, macIdentity in
        #expect(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")
        let mac = try ScriptedMac(identity: macIdentity)
        defer { mac.stop() }
        let hop = try PacketSizeHop(forwardingTo: mac.port, limit: limit)
        defer { hop.stop() }
        let tape = PathTape()
        let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { tape.record($0) })
        defer { session.disconnect() }

        let port = try #require(NWEndpoint.Port(rawValue: hop.port))
        let target = ClientSession.Target.discovered(DiscoveredHost(
            id: hostID, name: "Scripted Mac", endpoint: .hostPort(host: "127.0.0.1", port: port),
            protocolVersion: ProtocolInfo.version, interfaceCount: 1
        ))
        let attempt = Task { await session.connect(to: target, timeout: 10) }
        let control = try #require(await mac.nextConnection(), "the client never connected through the hop")
        _ = try await greet(control, serverID: hostID, alreadyPaired: true)
        await attempt.value
        try #require(await waitUntil(within: 10) { tape.isReady }, "the session did not reach ready through the hop")
        try await body(hop, control, AnsweringMac(control, answersPings: true), session, tape)
    }
}

private func picture(bytes: Int) -> EncodedVideoFrame {
    EncodedVideoFrame(
        isKeyframe: true, pixelWidth: 640, pixelHeight: 480,
        presentationTime: VideoTimestamp(value: 90, timescale: 90),
        data: Data((0..<bytes).map { UInt8(truncatingIfNeeded: $0 &* 31) })
    )
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A path that carries packets only up to a size below the connection's largest")
    struct PathMTUTests {
        private static let narrowLimit = 1300

        @Test("a picture the Mac sends reaches the app though full-size packets are dropped on the way")
        func aLargePictureArrivesThroughANarrowPath() async throws {
            try await withSessionThroughHop(limit: Self.narrowLimit) { hop, control, _, _, tape in
                let config = VideoStreamConfig(sourceID: "display:1", codec: .h264, pixelWidth: 640, pixelHeight: 480, parameterSets: [Data([1, 2, 3])])
                let large = picture(bytes: 200_000)
                control.send(.videoConfig, config)
                control.send(Frame(kind: .videoFrame, payload: large.encoded()))
                let arrived = await waitUntil(within: 6) { tape.pictures.contains(large) }
                #expect(arrived, "the picture never arrived; the hop dropped \(hop.dropped) packets over \(Self.narrowLimit) bytes")
            }
        }

        @Test("a large frame on a reliable stream reaches the app through the same path")
        func aLargeReliableFrameArrivesThroughANarrowPath() async throws {
            try await withSessionThroughHop(limit: Self.narrowLimit) { hop, control, _, _, tape in
                let clipboard = ClipboardPayload.image(Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 7) }))
                control.send(.clipboardContent, clipboard)
                let arrived = await waitUntil(within: 6) { tape.clipboards.contains(clipboard) }
                #expect(arrived, "the stream data never arrived; the hop dropped \(hop.dropped) packets over \(Self.narrowLimit) bytes")
            }
        }

        @Test("small packets keep crossing, so the session stays up and answers its pings while the picture is lost")
        func smallPacketsCrossWhileLargeOnesDoNot() async throws {
            try await withSessionThroughHop(limit: Self.narrowLimit) { _, control, answering, session, tape in
                let large = picture(bytes: 200_000)
                control.send(Frame(kind: .videoFrame, payload: large.encoded()))
                let marker = ClipboardPayload.text("small")
                control.send(.clipboardContent, marker)
                #expect(await waitUntil(within: 6) { tape.clipboards.contains(marker) }, "a small frame did not cross")
                #expect(await waitUntil(within: 6) { tape.pongs > 0 && !answering.frames(.ping).isEmpty }, "no ping was answered")
                #expect(session.phase == .ready)
                #expect(!tape.hasFailed)
            }
        }
    }
}
