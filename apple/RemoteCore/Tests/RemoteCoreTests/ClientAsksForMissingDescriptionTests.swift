import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("A ready session whose stream description never arrived asks the Mac for the picture again")
    struct AskingForMissingDescriptionTests {
        @Test func aMacThatNeverDescribesTheStreamIsAskedToPauseAndResumeThePicture() async throws {
            let pins = TestPins()
            defer { pins.destroy() }

            try await withTestEnds { client, macIdentity in
                let hostID = "paired-mac"
                #expect(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")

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
                _ = try await greet(link, serverID: hostID, alreadyPaired: true)
                #expect(await log.wait { $0.isReady }, "the session did not become ready")

                var asked: [Bool] = []
                while asked.count < 2, let frame = await link.next(within: VideoConfigWatch.waitBeforeAsking + 3) {
                    guard frame.kind == .command,
                          let command = try? MessageCodec.decode(RemoteCommand.self, from: frame.payload),
                          case .setVideoEnabled(let enabled) = command else { continue }
                    asked.append(enabled)
                }
                #expect(asked == [false, true], "the Mac was not asked to send the picture again")
            }
        }

        @Test func aMacThatStillSendsNoDescriptionAfterTheAsksIsDroppedSoTheSessionRedials() async throws {
            let pins = TestPins()
            defer { pins.destroy() }

            try await withTestEnds { client, macIdentity in
                let hostID = "paired-mac"
                #expect(pins.store.record(hostID: hostID, publicKey: macIdentity.publicKeyBytes), "the pin could not be stored")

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
                _ = try await greet(link, serverID: hostID, alreadyPaired: true)
                #expect(await log.wait { $0.isReady }, "the session did not become ready")

                let giveUp = VideoConfigWatch.waitBeforeAsking * Double(VideoConfigWatch.asksAllowed)
                    + VideoConfigWatch.waitBeforeRedialling + 4
                #expect(await log.wait(within: giveUp) { $0.hasFailed }, "a Mac that never describes the stream kept the session up")
            }
        }
    }
}
