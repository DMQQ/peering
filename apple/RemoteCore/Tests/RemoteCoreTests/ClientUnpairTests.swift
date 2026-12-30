import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    @Suite("Forgetting a Mac tells the Mac to unpair")
    struct ClientUnpairTests {
        /// What a Mac hears from a phone whose only copy of the pin is the one handed to the delivery, up to the goodbye.
        private func heard(unpairsOnRequest: Bool?) async throws -> (frames: [Frame], outcome: PushTokenForgetOutcome) {
            var result: (frames: [Frame], outcome: PushTokenForgetOutcome)?
            try await withTestEnds { client, macIdentity in
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let session = ClientSession(
                    identity: client, clientID: "phone-1", clientName: "Test iPhone",
                    pins: .holding(hostID: "mac-1", publicKey: macIdentity.publicKeyBytes), onEvent: { _ in }
                )
                let port = mac.port
                let delivery = Task {
                    await session.forgetPushTokenQuietly(on: .address(host: "127.0.0.1", port: port), unpairing: true, timeout: 10)
                }
                let link = try #require(await mac.nextConnection(), "the client never connected")
                _ = try await link.expect(.connectionRole)
                _ = try await link.expect(.clientHello)
                link.send(.serverHello, ServerHello(
                    serverID: "mac-1", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true,
                    unpairsOnRequest: unpairsOnRequest
                ))
                var frames: [Frame] = []
                while let frame = await link.next(within: 3) {
                    frames.append(frame)
                    if frame.kind == .goodbye { break }
                }
                result = (frames, await delivery.value)
            }
            return try #require(result)
        }

        @Test func aMacThatUnderstandsIsAskedToUnpairBeforeTheGoodbye() async throws {
            let (frames, outcome) = try await heard(unpairsOnRequest: true)
            let kinds = frames.map(\.kind).filter { [.unpair, .goodbye].contains($0) }
            #expect(kinds == [.unpair, .goodbye])
            #expect(outcome == .told)
        }

        /// A shipped Mac does not know the kind, so sending it could end the session before the token is forgotten.
        @Test func anOlderMacIsToldToForgetTheTokenAndNeverSentTheRequest() async throws {
            let (frames, _) = try await heard(unpairsOnRequest: nil)
            #expect(!frames.contains { $0.kind == .unpair })
            let forgets = frames.filter { frame in
                frame.kind == .terminalRequest
                    && (try? MessageCodec.decode(TerminalRequest.self, from: frame.payload)) == .registerPushToken(Data())
            }
            #expect(forgets.count == 1)
        }
    }
}
