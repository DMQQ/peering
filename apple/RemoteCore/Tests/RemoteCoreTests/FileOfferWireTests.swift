import Foundation
import Testing

@testable import RemoteCore

@Suite("A file the Mac offers the phone, on the wire")
struct FileOfferWireTests {
    @Test("a hello from a build before offers reads as not accepting them")
    func olderHelloSaysNo() throws {
        let json = #"{"clientID":"a","clientName":"Phone","protocolVersion":1,"wantsPairing":false}"#
        let hello = try MessageCodec.decode(ClientHello.self, from: Data(json.utf8))
        #expect(hello.acceptsFileOffers == nil)
    }

    @Test("a client that accepts offers says so")
    func helloSaysYes() throws {
        let hello = ClientHello(clientID: "a", clientName: "Phone", protocolVersion: 1, wantsPairing: false, acceptsFileOffers: true)
        let decoded = try MessageCodec.decode(ClientHello.self, from: MessageCodec.encode(hello))
        #expect(decoded.acceptsFileOffers == true)
    }

    @Test("a file and a folder survive the trip, the folder with no size")
    func offerRoundTrip() throws {
        let file = FileOffer(name: "report.pdf", path: "/Users/me/report.pdf", byteCount: 2_100_000, isFolder: false)
        let folder = FileOffer(name: "Photos", path: "/Users/me/Photos", byteCount: nil, isFolder: true)
        #expect(try MessageCodec.decode(FileOffer.self, from: MessageCodec.encode(file)) == file)
        #expect(try MessageCodec.decode(FileOffer.self, from: MessageCodec.encode(folder)) == folder)
    }

    @Test("an offer travels with input, not behind a file transfer")
    func routedInteractive() throws {
        let offer = FileOffer(name: "a", path: "/a", byteCount: 1, isFolder: false)
        let frame = Frame(kind: .fileOffer, payload: try MessageCodec.encode(offer))
        #expect(StreamRouting.stream(for: frame) == .interactive)
    }

    @Test("the kind byte is part of the wire and does not move")
    func kindByteIsStable() {
        #expect(MessageKind.fileOffer.rawValue == 0x2E)
    }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A real session receiving the Mac's file offers")
    struct FileOfferSessionTests {
        @Test("the phone says it accepts offers, and an offer the Mac sends reaches the app")
        func offerReachesTheApp() async throws {
            try await withReadySession { link, log, hello in
                #expect(hello.acceptsFileOffers == true)
                let offer = FileOffer(name: "report.pdf", path: "/Users/me/report.pdf", byteCount: 2_100_000, isFolder: false)
                link.send(.fileOffer, offer)
                #expect(await log.wait { $0.fileOffers == [offer] }, "the offer never reached the app")
            }
        }

        @Test("an offer this build cannot read is dropped and the session carries on")
        func unreadableOfferKeepsTheSession() async throws {
            try await withReadySession { link, log, _ in
                link.send(Frame(kind: .fileOffer, payload: Data("not json".utf8)))
                let next = FileOffer(name: "notes.txt", path: "/Users/me/notes.txt", byteCount: 12, isFolder: false)
                link.send(.fileOffer, next)
                #expect(await log.wait { $0.fileOffers == [next] }, "the readable offer after it never arrived")
                #expect(log.hasFailed == false)
            }
        }

        private func withReadySession(_ body: (MacLink, SessionLog, ClientHello) async throws -> Void) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                let hostID = "offering-mac"
                #expect(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
                defer { session.disconnect() }
                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
                let link = try #require(await mac.nextConnection(), "the client never connected")
                let hello = try await greet(link, serverID: hostID, alreadyPaired: true)
                #expect(await log.wait { $0.isReady }, "the session did not become ready")
                try await body(link, log, hello)
            }
        }
    }
}
