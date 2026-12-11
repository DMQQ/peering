import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Dialling a paired Mac at its Tailscale address")
    struct ClientTailnetDialTests {
        private static func session(_ client: SelfSignedIdentity, pins: TestPins, log: SessionLog) -> ClientSession {
            ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
        }

        @Test("with the pin on file the session reaches ready, with no relay involved")
        func pinnedDialConnects() async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                let hostID = "tailnet-mac"
                #expect(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let session = Self.session(client, pins: pins, log: log)
                defer { session.disconnect() }

                await session.connect(to: .tailnet(hostID: hostID, name: "Mac", host: "127.0.0.1", port: mac.port), timeout: 10)
                let link = try #require(await mac.nextConnection(), "the client never connected")
                _ = try await greet(link, serverID: hostID, alreadyPaired: true)

                #expect(await log.wait { $0.isReady })
                #expect(session.serverKey == macIdentity.publicKeyBytes)
            }
        }

        @Test("a Mac whose key is not the pinned one is refused at the handshake")
        func anotherKeyIsRefused() async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                let hostID = "tailnet-mac"
                #expect(pins.store.record(hostID: hostID, publicKey: Data([0x04] + [UInt8](repeating: 0x11, count: 64))))
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let session = Self.session(client, pins: pins, log: log)
                defer { session.disconnect() }

                await session.connect(to: .tailnet(hostID: hostID, name: "Mac", host: "127.0.0.1", port: mac.port), timeout: 10)

                #expect(await log.wait { $0.failure != nil })
                #expect(!log.isReady)
            }
        }

        @Test("with no pin on file nothing is dialled")
        func noPinNoDial() async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let session = Self.session(client, pins: pins, log: log)
                defer { session.disconnect() }

                await session.connect(to: .tailnet(hostID: "unpaired", name: "Mac", host: "127.0.0.1", port: mac.port), timeout: 10)

                #expect(await log.wait { $0.failure != nil })
                #expect(session.failureReason == .noPinOnFile)
            }
        }
    }
}
