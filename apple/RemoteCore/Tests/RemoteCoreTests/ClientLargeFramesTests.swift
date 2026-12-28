import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("Large frames from the Mac, before and after it is proven")
    struct ClientLargeFrames {
        private static let hostID = "large-frames-mac"
        /// The size of what a real Mac sends on the control stream right behind its hello: the capture catalogue with its thumbnails, the wallpaper.
        private static let wallpaper = Frame(kind: .wallpaper, payload: Data(repeating: 0x57, count: 1_500_000))
        private static let unreadable = "The Mac sent something this app could not read."

        /// Dials by address, so the key is checked against the pin at the hello, and takes the phone's hello.
        private func withRig(paired: Bool, _ body: (MacLink, ClientSession, SessionLog) async throws -> Void) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                if paired { #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes)) }
                let mac = try ScriptedMac(identity: macIdentity)
                defer { mac.stop() }
                let log = SessionLog()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
                defer { session.disconnect() }
                await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
                let link = try #require(await mac.nextConnection(), "the client never connected")
                _ = try await link.expect(.connectionRole)
                _ = try await link.expect(.clientHello)
                try await body(link, session, log)
            }
        }

        private static func hello(alreadyPaired: Bool) throws -> Frame {
            Frame(kind: .serverHello, payload: try MessageCodec.encode(ServerHello(
                serverID: hostID, hostName: "Scripted Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: alreadyPaired
            )))
        }

        /// The first bytes of a frame far over the unproven limit, with none of its body.
        private static var largeFrameHeader: Data {
            FrameEncoder.encode(wallpaper).prefix(5)
        }

        private func wallpapers(in log: SessionLog) -> [Data] {
            log.all.compactMap { if case .wallpaper(let bytes) = $0 { bytes } else { nil } }
        }

        private func position(in log: SessionLog, of matches: (ClientSession.Event) -> Bool) -> Int? {
            log.all.firstIndex(where: matches)
        }

        @Test func megabyteFramesInTheReadThatCarriesTheHelloReachTheApp() async throws {
            try await withRig(paired: true) { link, session, log in
                link.quic.sendInOneRead([try Self.hello(alreadyPaired: true), Self.wallpaper, Self.wallpaper])

                try #require(await log.wait { wallpapers(in: $0).count == 2 }, "the session ended on the frames behind the hello: \(log.phases)")
                #expect(wallpapers(in: log) == [Self.wallpaper.payload, Self.wallpaper.payload])
                #expect(session.isReady)
                let ready = try #require(position(in: log) { if case .phase(.ready) = $0 { true } else { false } })
                let first = try #require(position(in: log) { if case .wallpaper = $0 { true } else { false } })
                #expect(ready < first)
            }
        }

        @Test func megabyteFramesInTheReadThatCarriesThePairingResultReachTheApp() async throws {
            try await withRig(paired: false) { link, session, log in
                link.sendHello(serverID: Self.hostID, alreadyPaired: false)
                _ = try await link.expect(.pairCommit)
                try await link.pairUntilConfirmed(session, log)
                link.quic.sendInOneRead([Frame(kind: .pairResult, payload: try MessageCodec.encode(PairResult(accepted: true))), Self.wallpaper])

                try #require(await log.wait { !wallpapers(in: $0).isEmpty }, "the session ended on the frame behind the pairing result: \(log.phases)")
                #expect(wallpapers(in: log) == [Self.wallpaper.payload])
                #expect(session.isReady)
            }
        }

        @Test func aLargeFrameAheadOfTheHelloIsRefusedOnItsHeader() async throws {
            try await withRig(paired: true) { link, session, log in
                link.quic.sendUnframed(Self.largeFrameHeader, onStreamOf: .wallpaper)

                try #require(await log.wait(within: 3) { $0.failure != nil }, "a Mac that has proved nothing had the phone wait for a megabyte: \(log.phases)")
                #expect(log.failure == Self.unreadable)
                #expect(session.failureCause == .handshakeUnreadable)
            }
        }

        @Test func aLargeFrameWhileTheCodeIsStillToBeComparedIsRefusedOnItsHeader() async throws {
            try await withRig(paired: false) { link, session, log in
                link.sendHello(serverID: Self.hostID, alreadyPaired: false)
                _ = try await link.expect(.pairCommit)
                link.quic.sendUnframed(Self.largeFrameHeader, onStreamOf: .wallpaper)

                try #require(await log.wait(within: 3) { $0.failure != nil }, "a Mac nobody has compared codes with had the phone wait for a megabyte: \(log.phases)")
                #expect(log.failure == Self.unreadable)
                #expect(session.failureCause == .handshakeUnreadable)
            }
        }
    }
}
