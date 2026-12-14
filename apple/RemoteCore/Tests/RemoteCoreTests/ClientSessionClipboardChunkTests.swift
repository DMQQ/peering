import Foundation
import Network
import Testing

@testable import RemoteCore

private final class ClipboardTape: @unchecked Sendable {
    /// Guards `payloads`.
    private let lock = NSLock()
    private var payloads: [ClipboardPayload] = []

    func record(_ event: ClientSession.Event) {
        if case .clipboard(let payload) = event { lock.withLock { payloads.append(payload) } }
    }

    var all: [ClipboardPayload] { lock.withLock { payloads } }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A clipboard too big for one frame, over QUIC")
    struct ClientSessionClipboardChunks {
        private static let hostID = "clipboard-mac"

        private func withReadySession(
            _ body: (MacLink, ClientSession, ClipboardTape) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let tape = ClipboardTape()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { tape.record($0) })
                defer { session.disconnect() }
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
                try await body(link, session, tape)
            }
        }

        @Test func aLongClipboardFromTheMacIsPutBackTogetherByThePhone() async throws {
            try await withReadySession { link, _, tape in
                let text = String(repeating: "x", count: VideoChunk.maxPayload + 10)
                let payload = try MessageCodec.encode(ClipboardPayload.text(text))
                let chunks = ClipboardTransfer.frames(kind: .clipboardContent, payload: payload, frameID: 7)
                #expect(chunks.count > 1)
                for chunk in chunks { link.send(chunk) }

                let arrived = await waitUntil(within: 5) { tape.all.contains(.text(text)) }
                #expect(arrived, "a clipboard over one frame never reached the app: \(tape.all.count) payloads")
            }
        }

        @Test func aLargeClipboardPictureFromThePhoneArrivesAsOneCommandAtTheMac() async throws {
            try await withReadySession { link, session, _ in
                let png = Data((0..<(VideoChunk.maxPayload * 2)).map { UInt8($0 % 251) })
                #expect(session.pushClipboardImage(png))

                var reassembler = ClipboardTransfer.reassembler()
                var whole: Frame?
                let deadline = Date().addingTimeInterval(5)
                while whole == nil, Date() < deadline {
                    guard let frame = await link.next(within: 1) else { continue }
                    if frame.kind == .videoChunk { whole = try? reassembler.ingest(frame) }
                }
                let frame = try #require(whole, "the Mac never received the picture whole")
                #expect(try MessageCodec.decode(RemoteCommand.self, from: frame.payload) == .pushClipboardImage(png: png))
            }
        }
    }
}
