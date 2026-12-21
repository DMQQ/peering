import Foundation
import Network
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("The hello exchange")
    struct ClientSessionHandshake {
        private static let hostID = "hello-mac"

        private enum Pin {
            case none
            case macKey
            case otherKey
        }

        private func withRig(
            pin: Pin,
            _ body: (ScriptedMac, ClientSession, SessionLog, SelfSignedIdentity, TestPins) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                switch pin {
                case .none: break
                case .macKey: #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                case .otherKey: #expect(pins.store.record(hostID: Self.hostID, publicKey: Data([0x04] + [UInt8](repeating: 0x33, count: 64))))
                }
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
                defer { session.disconnect() }
                try await body(mac, session, log, macIdentity, pins)
            }
        }

        private func discovered(_ mac: ScriptedMac) throws -> ClientSession.Target {
            let port = try #require(NWEndpoint.Port(rawValue: mac.port))
            return .discovered(DiscoveredHost(
                id: Self.hostID, name: "Scripted Mac",
                endpoint: .hostPort(host: "127.0.0.1", port: port),
                protocolVersion: ProtocolInfo.version, interfaceCount: 1
            ))
        }

        /// Dials by address and takes the hello the phone sends, leaving the Mac's answer to the test.
        private func dialAndTakeHello(_ mac: ScriptedMac, _ session: ClientSession) async throws -> MacLink {
            await session.connect(to: .address(host: "127.0.0.1", port: mac.port), timeout: 10)
            let link = try #require(await mac.nextConnection(), "the client never connected")
            _ = try await link.expect(.connectionRole)
            _ = try await link.expect(.clientHello)
            return link
        }

        private func sendHello(_ link: MacLink, version: UInt16, alreadyPaired: Bool = false) {
            link.send(.serverHello, ServerHello(serverID: Self.hostID, hostName: "Scripted Mac", protocolVersion: version, alreadyPaired: alreadyPaired))
        }

        private func helloSent(_ mac: ScriptedMac, to target: ClientSession.Target, _ session: ClientSession) async throws -> ClientHello {
            let attempt = Task { await session.connect(to: target, timeout: 10) }
            defer { attempt.cancel() }
            let link = try #require(await mac.nextConnection(), "the client never connected")
            _ = try await link.expect(.connectionRole)
            return try MessageCodec.decode(ClientHello.self, from: try await link.expect(.clientHello).payload)
        }

        @Test func aPairedMacIsToldWhatToResumeWhoThePhoneIsAndThatItTakesOver() async throws {
            try await withRig(pin: .macKey) { mac, session, _, _, _ in
                session.resumeSource = .window(42)
                session.takesOver = true
                session.sessionRef = "ref-1"
                let hello = try await helloSent(mac, to: try discovered(mac), session)

                #expect(hello.takesOver == true)
                #expect(hello.resumeSource == .window(42))
                #expect(hello.sessionRef == "ref-1")
                #expect(hello.wantsPairing == false)
                #expect(hello.lostPairing == nil)
                #expect(hello.clientID == "phone-1")
                #expect(hello.clientName == "Test iPhone")
                #expect(hello.protocolVersion == ProtocolInfo.version)
                #expect(hello.supportsStreams == nil, "a QUIC connection asked for streams it carries itself")
                #expect(hello.supportsDirectCandidates == true && hello.supportsFrontmostApp == true)
                #expect(hello.readsAgentThinking == true && hello.readsWallpaper == true && hello.acceptsFileOffers == true && hello.readsHostSettings == true)
            }
        }

        @Test func aPairedMacIsNotAskedToBeTakenOverUnlessThePersonChoseIt() async throws {
            try await withRig(pin: .macKey) { mac, session, _, _, _ in
                let hello = try await helloSent(mac, to: try discovered(mac), session)
                #expect(hello.takesOver == nil)
                #expect(hello.resumeSource == nil)
            }
        }

        @Test func aMacTheDialledIDHasNoPinForIsToldThePairingWasLostAndNothingIsResumedOrTakenOver() async throws {
            try await withRig(pin: .none) { mac, session, _, _, _ in
                session.resumeSource = .display(1)
                session.takesOver = true
                let hello = try await helloSent(mac, to: try discovered(mac), session)

                #expect(hello.wantsPairing == true)
                #expect(hello.lostPairing == true)
                #expect(hello.takesOver == nil, "a Mac this phone has not paired with was asked to hand over its session")
                #expect(hello.resumeSource == nil)
            }
        }

        @Test func aMacDialledByBareAddressIsNotToldAPairingWasLost() async throws {
            try await withRig(pin: .none) { mac, session, _, _, _ in
                let hello = try await helloSent(mac, to: .address(host: "127.0.0.1", port: mac.port), session)
                #expect(hello.wantsPairing == true)
                #expect(hello.lostPairing == nil)
            }
        }

        @Test func aMacOnAnotherProtocolVersionIsReportedAsThatMismatchAndGetsNothingMore() async throws {
            try await withRig(pin: .none) { mac, session, log, _, _ in
                let link = try await dialAndTakeHello(mac, session)
                let hostVersion = ProtocolInfo.version &+ 1
                sendHello(link, version: hostVersion)

                try #require(await log.wait { $0.failure != nil })
                let expected = ClientSession.Failure.protocolMismatch(client: ProtocolInfo.version, host: hostVersion)
                #expect(log.failure == expected.errorDescription)
                #expect(session.failureReason == .protocolMismatch)
                #expect(session.failureCause == .protocolMismatch(client: ProtocolInfo.version, host: hostVersion))
                #expect(session.serverHello == nil, "a hello that was refused was kept as the Mac's")
                #expect(!log.isReady)
                #expect(await link.next(within: 0.5)?.kind != .pairCommit, "the phone began pairing with a Mac it refused")
            }
        }

        @Test func aHelloAnswerThatCannotBeDecodedFailsAsUnreadable() async throws {
            try await withRig(pin: .none) { mac, session, log, _, _ in
                let link = try await dialAndTakeHello(mac, session)
                link.send(Frame(kind: .serverHello, payload: Data("not json".utf8)))

                try #require(await log.wait { $0.failure != nil })
                #expect(log.failure == "The Mac's hello could not be read.")
                #expect(session.failureReason == .handshake)
                #expect(session.failureCause == .handshakeUnreadable)
                #expect(session.phase == .failed("The Mac's hello could not be read."))
            }
        }

        @Test func aRefusalTheClientDoesNotKnowIsAnUnexpectedFrameAndNotAnotherDevice() async throws {
            try await withRig(pin: .none) { mac, session, log, _, _ in
                let link = try await dialAndTakeHello(mac, session)
                link.send(.error, ErrorPayload(code: "notPaired", message: "This phone is not paired."))

                try #require(await log.wait { $0.failure != nil })
                #expect(log.failure == ClientSession.Failure.unexpected(.error, expected: "serverHello").errorDescription)
                #expect(session.failureReason == .handshake)
                #expect(session.failureCause == .handshakeUnreadable)
            }
        }

        @Test func aSecondConnectWhileOneIsUnderWayIsToldBusyAndTheFirstCarriesOn() async throws {
            try await withRig(pin: .macKey) { mac, session, log, _, _ in
                let target = try discovered(mac)
                let first = Task { await session.connect(to: target, timeout: 10) }
                let link = try #require(await mac.nextConnection(), "the client never connected")
                _ = try await link.expect(.connectionRole)
                _ = try await link.expect(.clientHello)
                await first.value

                await session.connect(to: target, timeout: 10)
                let busy = ClientSession.Failure.busy.errorDescription
                #expect(log.phases.contains(.failed(busy ?? "")), "the second connect was not told it was busy: \(log.phases)")
                #expect(session.phase == .handshaking, "the busy answer disturbed the attempt under way")
                #expect(session.failureCause == nil)

                sendHello(link, version: ProtocolInfo.version, alreadyPaired: true)
                #expect(await log.wait { $0.isReady }, "the first attempt did not finish after the second was turned away")
            }
        }

        @Test func aMacThatClosesBeforeAnsweringTheHelloFailsWithTheNetworksReason() async throws {
            try await withRig(pin: .none) { mac, session, log, _, _ in
                let link = try await dialAndTakeHello(mac, session)
                link.hangUp()

                try #require(await log.wait { $0.failure != nil })
                let message = try #require(log.failure)
                #expect(transportSentences.contains(message), "not a network sentence: \(message)")
                #expect(!log.isReady)
                #expect(session.failureCause != nil)
            }
        }

        @Test(.timeLimit(.minutes(1))) func aMacThatNeverAnswersTheHelloFailsAtTheHandshakeDeadline() async throws {
            try await withRig(pin: .none) { mac, session, log, _, _ in
                _ = try await dialAndTakeHello(mac, session)
                #expect(session.phase == .handshaking)

                let failed = await log.wait(within: ConnectDeadlines.handshake + 10) { $0.failure != nil }
                #expect(failed, "a Mac that never answered the hello held the handshake open: \(log.phases)")
                #expect(log.failure == ClientSession.Failure.handshakeTimedOut.errorDescription)
                #expect(session.failureReason == .timedOut)
                #expect(session.failureCause == .handshakeTimedOut)
            }
        }

        @Test func aDiscoveredMacWithAnotherKeyThanThePinIsFailedBeforeAnyHelloIsSent() async throws {
            try await withRig(pin: .otherKey) { mac, session, log, _, _ in
                await session.connect(to: try discovered(mac), timeout: 10)
                try #require(await log.wait { $0.failure != nil })

                #expect(!log.isReady)
                if let link = await mac.nextConnection(within: 1) {
                    #expect(await link.next(within: 0.5)?.kind != .clientHello, "a hello went to a Mac whose key is not the pinned one")
                }
                #expect(session.serverHello == nil)
            }
        }
    }
}
