import Foundation
import Network
import Testing

@testable import RemoteCore

/// What one reader took off a session's ordered stream, in the order it took it.
private final class StreamReading: @unchecked Sendable {
    /// Guards `events`.
    private let lock = NSLock()
    private var events: [ClientSession.Event] = []
    private var reader: Task<Void, Never>?

    init(_ session: ClientSession) {
        let stream = session.events
        reader = Task { [weak self] in
            for await event in stream { self?.lock.withLock { self?.events.append(event) } }
        }
    }

    /// Returns once the stream has ended, or not at all.
    func untilTheStreamEnds() async { await reader?.value }

    func picked<T>(_ pick: (ClientSession.Event) -> T?) -> [T] {
        lock.withLock { events.compactMap(pick) }
    }

    /// One word for each thing the Mac says about a shell.
    var shellWords: [String] {
        picked { event -> String? in
            switch event {
            case .terminal(.created(let info)): "opened \(info.name)"
            case .terminal(.output(_, let data)): String(decoding: data, as: UTF8.self)
            case .terminal(.closed(let id)): "closed \(id.uuidString)"
            default: nil
            }
        }
    }

    /// The indexes of each piece of a chat's replay.
    var replayPieces: [[UInt64]] {
        picked { event -> [UInt64]? in
            if case .agent(.replay(_, let events, _, _)) = event { return events.map(\.index) } else { return nil }
        }
    }
}

private final class FrameCount: @unchecked Sendable {
    /// Guards `count`.
    private let lock = NSLock()
    private var count = 0

    func note(_ event: ClientSession.Event) {
        switch event {
        case .video(.frame), .audio(.frame): lock.withLock { count += 1 }
        default: break
        }
    }

    var value: Int { lock.withLock { count } }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A session's events are read in the order they were reported")
    struct ClientSessionEventOrder {
        private static let hostID = "ordered-mac"

        private func withSession(
            onEvent: @escaping @Sendable (ClientSession.Event) -> Void = { _ in },
            _ body: (MacLink, ClientSession, StreamReading) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                defer { mac.stop() }
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: onEvent)
                defer { session.disconnect() }
                let reading = StreamReading(session)

                let port = try #require(NWEndpoint.Port(rawValue: mac.port))
                let host = DiscoveredHost(
                    id: Self.hostID, name: "Scripted Mac", endpoint: .hostPort(host: "127.0.0.1", port: port),
                    protocolVersion: ProtocolInfo.version, interfaceCount: 1
                )
                let attempt = Task { await session.connect(to: .discovered(host), timeout: 10) }
                let link = try #require(await mac.nextConnection(), "the client never connected")
                try await greet(link, serverID: Self.hostID, alreadyPaired: true)
                await attempt.value
                try #require(await waitUntil(within: 5) { session.isReady }, "the session did not reach ready")
                try await body(link, session, reading)
            }
        }

        /// One shell opened, printing and closed, then a chat's conversation in three pieces: what the Mac sends, and what the reader should make of each.
        private func burst(_ round: Int, chat: UUID) -> (frames: [Frame], shellWords: [String], replayPieces: [[UInt64]]) {
            let shell = TerminalSessionInfo(id: UUID(), name: "shell \(round)", isRunning: true)
            var events: [(MessageKind, any Encodable)] = [(.terminalEvent, TerminalEvent.created(shell))]
            var words = ["opened shell \(round)"]
            for line in 0..<8 {
                events.append((.terminalEvent, TerminalEvent.output(sessionID: shell.id, data: Data("\(round):\(line)".utf8))))
                words.append("\(round):\(line)")
            }
            events.append((.terminalEvent, TerminalEvent.closed(sessionID: shell.id)))
            words.append("closed \(shell.id.uuidString)")
            var pieces: [[UInt64]] = []
            for piece in 0..<3 {
                let first = UInt64(round * 100 + piece * 2 + 1)
                let replay = AgentEvent.replay(
                    sessionID: chat,
                    events: [first, first + 1].map { AgentStreamEvent(index: $0, payload: .textFinal(text: "said \($0)")) },
                    isLast: piece == 2, truncatedAtFront: false
                )
                events.append((.agentEvent, replay))
                pieces.append([first, first + 1])
            }
            let frames = events.compactMap { kind, value in (try? MessageCodec.encode(value)).map { Frame(kind: kind, payload: $0) } }
            return (frames, words, pieces)
        }

        /// Each of the two is held to its own order and not to the other's: shells and chats travel on separate streams of the wire, and which stream is read first is not the Mac's to say.
        @Test("a shell opening, printing and closing, and a chat's replay, are each read in the order the Mac sent them, round after round")
        func aBurstIsReadInTheOrderItWasSent() async throws {
            try await withSession { link, _, reading in
                let chat = UUID()
                var shellWords: [String] = []
                var replayPieces: [[UInt64]] = []
                for round in 0..<60 {
                    let round = burst(round, chat: chat)
                    #expect(round.frames.count == round.shellWords.count + round.replayPieces.count)
                    for frame in round.frames { link.send(frame) }
                    shellWords += round.shellWords
                    replayPieces += round.replayPieces
                }

                let arrived = await waitUntil(within: 20) {
                    reading.shellWords.count >= shellWords.count && reading.replayPieces.count >= replayPieces.count
                }
                try #require(arrived, "only \(reading.shellWords.count) and \(reading.replayPieces.count) events arrived")
                #expect(reading.shellWords == shellWords)
                #expect(reading.replayPieces == replayPieces)
            }
        }

        @Test("the phases are read in the order the session passed through them, and the stream ends with the disconnect")
        func thePhasesAreInOrderAndTheStreamEnds() async throws {
            try await withSession { _, session, reading in
                session.disconnect()
                await reading.untilTheStreamEnds()

                let phases = reading.picked { event -> ClientSession.Phase? in
                    if case .phase(let phase) = event { return phase } else { return nil }
                }
                #expect(phases == [.connecting, .handshaking, .ready, .disconnected])
            }
        }

        @Test("the frames of the picture and the sound go to the callback and stay off the stream, which still carries their descriptions")
        func framesStayOffTheStream() async throws {
            let frames = FrameCount()
            try await withSession(onEvent: { frames.note($0) }) { link, session, reading in
                let time = VideoTimestamp(value: 1, timescale: 600)
                link.send(.videoConfig, VideoStreamConfig(sourceID: "display:1", codec: .h264, pixelWidth: 640, pixelHeight: 480, parameterSets: [Data([1, 2, 3]), Data([4, 5])]))
                link.send(Frame(kind: .videoFrame, payload: EncodedVideoFrame(
                    isKeyframe: true, pixelWidth: 640, pixelHeight: 480, presentationTime: time, data: Data([9, 9, 9, 9])
                ).encoded()))
                link.send(.audioConfig, AudioStreamConfig(codec: .pcmFloat32, sampleRate: 48_000, channelCount: 1))
                link.send(Frame(kind: .audioFrame, payload: EncodedAudioFrame(
                    sampleCount: 1, channelCount: 1, presentationTime: time, samples: Data(count: 4)
                ).encoded()))

                try #require(await waitUntil(within: 5) { frames.value == 2 }, "the callback was given \(frames.value) frames")
                // Read to its end, so nothing the session queued is left unseen.
                session.disconnect()
                await reading.untilTheStreamEnds()
                let kinds = reading.picked { event -> String? in
                    switch event {
                    case .video(.config): "picture described"
                    case .video(.frame): "picture frame"
                    case .audio(.config): "sound described"
                    case .audio(.frame): "sound frame"
                    default: nil
                    }
                }
                #expect(kinds == ["picture described", "sound described"])
            }
        }
    }
}
