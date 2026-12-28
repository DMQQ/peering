import Foundation
import Testing

@testable import RemoteCore

/// A hello as a build from before the field put it on the wire.
private let olderServerHello = Data(#"{"serverID":"paired-mac","hostName":"Scripted Mac","protocolVersion":21,"alreadyPaired":true,"hostPlatform":"macos","answersPathPings":true,"acceptsHostSettings":true}"#.utf8)
private let olderClientHello = Data(#"{"clientID":"phone-1","clientName":"iPhone","protocolVersion":21,"wantsPairing":false,"supportsFrontmostApp":true,"readsHostSettings":true}"#.utf8)

@Suite("A hello that says its sender skips what it has no name for")
struct SkipsUnknownMessagesHelloTests {
    @Test func aHelloFromBeforeTheFieldStillDecodesAndReadsAsNotSkipping() throws {
        let server = try MessageCodec.decode(ServerHello.self, from: olderServerHello)
        #expect(server.skipsUnknownMessages == nil)
        #expect(server.serverID == "paired-mac")
        #expect(server.acceptsHostSettings == true)

        let client = try MessageCodec.decode(ClientHello.self, from: olderClientHello)
        #expect(client.skipsUnknownMessages == nil)
        #expect(client.clientID == "phone-1")
        #expect(client.readsHostSettings == true)
    }

    @Test func aHelloThatDoesNotSayItSendsNoKeyForIt() throws {
        let server = ServerHello(serverID: "mac-1", hostName: "Mac", protocolVersion: 21, alreadyPaired: true)
        #expect(WireSampleValues.sortedJSON(server) == #"{"alreadyPaired":true,"hostName":"Mac","protocolVersion":21,"serverID":"mac-1"}"#)

        let client = ClientHello(clientID: "phone-1", clientName: "iPhone", protocolVersion: 21, wantsPairing: false)
        #expect(WireSampleValues.sortedJSON(client) == #"{"clientID":"phone-1","clientName":"iPhone","protocolVersion":21,"wantsPairing":false}"#)
    }

    @Test func theFieldSurvivesTheWireOnBothHellos() throws {
        let server = ServerHello(serverID: "mac-1", hostName: "Mac", protocolVersion: 21, alreadyPaired: true, skipsUnknownMessages: true)
        #expect(try MessageCodec.decode(ServerHello.self, from: MessageCodec.encode(server)).skipsUnknownMessages == true)

        let client = ClientHello(clientID: "phone-1", clientName: "iPhone", protocolVersion: 21, wantsPairing: false, skipsUnknownMessages: true)
        #expect(try MessageCodec.decode(ClientHello.self, from: MessageCodec.encode(client)).skipsUnknownMessages == true)
    }

    /// How a build from before the field reads a hello that carries it: both hellos have always been decoded as plain `Codable` structs, which pass over a key they have no property for.
    @Test func aKeyAHelloHasNoPropertyForIsPassedOver() throws {
        let server = try MessageCodec.decode(ServerHello.self, from: Data(#"{"serverID":"mac-1","hostName":"Mac","protocolVersion":21,"alreadyPaired":true,"saysSomethingNewer":true}"#.utf8))
        #expect(server == ServerHello(serverID: "mac-1", hostName: "Mac", protocolVersion: 21, alreadyPaired: true))

        let client = try MessageCodec.decode(ClientHello.self, from: Data(#"{"clientID":"phone-1","clientName":"iPhone","protocolVersion":21,"wantsPairing":false,"saysSomethingNewer":true}"#.utf8))
        #expect(client == ClientHello(clientID: "phone-1", clientName: "iPhone", protocolVersion: 21, wantsPairing: false))
    }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Whether the Mac a session reached skips what it has no name for")
    struct PeerSkipsUnknownMessagesTests {
        private static let hostID = "paired-mac"

        @Test func isFalseForAMacFromBeforeTheField() async throws {
            let outcome = try await connect(answering: olderServerHello)
            #expect(outcome.ready, "an older Mac's hello has to bring the session up")
            #expect(!outcome.peerSkips)
        }

        @Test func isTrueForAMacThatSaysSo() async throws {
            let outcome = try await connect(answering: try MessageCodec.encode(hello(skipsUnknownMessages: true)))
            #expect(outcome.ready)
            #expect(outcome.peerSkips)
        }

        @Test func isFalseForAMacThatSaysItDoesNot() async throws {
            let outcome = try await connect(answering: try MessageCodec.encode(hello(skipsUnknownMessages: false)))
            #expect(outcome.ready)
            #expect(!outcome.peerSkips)
        }

        @Test func isFalseUntilTheMacsHelloIsRead() async throws {
            let outcome = try await connect(answering: try MessageCodec.encode(hello(skipsUnknownMessages: true)))
            #expect(!outcome.skippedBeforeTheHello)
            #expect(outcome.peerSkips)
        }

        /// The Mac's own session lives in the host app, where it keeps `hello.skipsUnknownMessages == true` as its fact about the phone. This is the hello it reads that from, beside one from a phone built before the field.
        @Test func thePhoneTellsTheMacThatItSkipsAndAnOlderPhoneDoesNot() async throws {
            let outcome = try await connect(answering: olderServerHello)
            #expect(outcome.sentHello.skipsUnknownMessages == true)
            #expect(try MessageCodec.decode(ClientHello.self, from: olderClientHello).skipsUnknownMessages != true)
        }

        private struct Outcome {
            let ready: Bool
            let skippedBeforeTheHello: Bool
            let peerSkips: Bool
            let sentHello: ClientHello
        }

        private func hello(skipsUnknownMessages: Bool) -> ServerHello {
            ServerHello(
                serverID: Self.hostID, hostName: "Scripted Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true,
                skipsUnknownMessages: skipsUnknownMessages
            )
        }

        private func connect(answering serverHello: Data) async throws -> Outcome {
            let pins = TestPins()
            defer { pins.destroy() }
            return try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }

                let log = SessionLog()
                let session = ClientSession(
                    identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) }
                )
                defer { session.disconnect() }

                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
                let link = try #require(await mac.nextConnection(), "the client never connected")
                _ = try await link.expect(.connectionRole)
                let sent = try MessageCodec.decode(ClientHello.self, from: try await link.expect(.clientHello).payload)
                let before = session.peerSkipsUnknownMessages
                link.send(Frame(kind: .serverHello, payload: serverHello))
                let ready = await log.wait { $0.isReady }
                return Outcome(ready: ready, skippedBeforeTheHello: before, peerSkips: session.peerSkipsUnknownMessages, sentHello: sent)
            }
        }
    }
}
