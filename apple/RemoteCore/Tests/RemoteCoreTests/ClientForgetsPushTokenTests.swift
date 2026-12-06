import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Pressing Disconnect tells the Mac to forget the phone's push token")
    struct ForgettingPushTokenTests {
        @Test func theRequestReachesTheMacEvenThoughTheCallerLetsGoOfTheSessionAtOnce() async throws {
            let pins = TestPins()
            defer { pins.destroy() }

            try await withTestEnds { client, macIdentity in
                let hostID = "paired-mac"
                #expect(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")

                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }

                let log = SessionLog()
                var session: ClientSession? = ClientSession(
                    identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) }
                )
                await session?.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
                let link = try #require(await mac.nextConnection(), "the client never connected")
                _ = try await greet(link, serverID: hostID, alreadyPaired: true)
                #expect(await log.wait { $0.isReady }, "the session did not become ready")

                // What the app does when Disconnect is pressed: ask, then drop the only reference.
                session?.disconnectAfterForgettingPushToken()
                session = nil

                var forgotten = false
                while let frame = await link.next(within: 3) {
                    guard frame.kind == .terminalRequest,
                          let request = try? MessageCodec.decode(TerminalRequest.self, from: frame.payload),
                          case .registerPushToken(let token) = request else { continue }
                    forgotten = token.isEmpty
                    break
                }
                #expect(forgotten, "the Mac was never told to forget the token")
            }
        }
    }
}
