import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("The phone reads the Mac's app version from the hello")
    struct HostBuildTests {
        @Test func theVersionTheMacSentIsOnTheSession() async throws {
            let hello = ServerHello(
                serverID: "paired-mac", hostName: "Scripted Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true,
                hostAppVersion: "1.4.2", hostAppBuild: "87", hostSystemVersion: "15.2.1"
            )
            let seen = try await helloSeenBySession(sending: hello)
            #expect(seen?.hostAppVersion == "1.4.2")
            #expect(seen?.hostAppBuild == "87")
            #expect(seen?.hostSystemVersion == "15.2.1")
        }

        @Test func aMacThatSentNoVersionLeavesItAbsent() async throws {
            let hello = ServerHello(
                serverID: "paired-mac", hostName: "Scripted Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true
            )
            let seen = try await helloSeenBySession(sending: hello)
            #expect(seen != nil)
            #expect(seen?.hostAppVersion == nil)
            #expect(seen?.hostAppBuild == nil)
            #expect(seen?.hostSystemVersion == nil)
        }

        private func helloSeenBySession(sending hello: ServerHello) async throws -> ServerHello? {
            let pins = TestPins()
            defer { pins.destroy() }
            return try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: hello.serverID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")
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
                _ = try await link.expect(.clientHello)
                link.send(.serverHello, hello)
                #expect(await log.wait { $0.isReady }, "the session did not become ready")
                return session.serverHello
            }
        }
    }
}
