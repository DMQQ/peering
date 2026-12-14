import Foundation
import Network
import Testing

@testable import RemoteCore

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("What the phone sends a ready Mac")
    struct ClientSessionCommands {
        private static let hostID = "commands-mac"

        private func makeSession(
            _ body: (ScriptedMac, ClientSession, SessionLog, SelfSignedIdentity, TestPins) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let log = SessionLog()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { log.record($0) })
                defer { session.disconnect() }
                try await body(mac, session, log, macIdentity, pins)
            }
        }

        private func bringUp(
            _ mac: ScriptedMac, _ session: ClientSession, _ log: SessionLog, announcing: ((inout ServerHello) -> Void)? = nil
        ) async throws -> (MacLink, AnsweringMac) {
            let port = try #require(NWEndpoint.Port(rawValue: mac.port))
            let host = DiscoveredHost(
                id: Self.hostID, name: "Scripted Mac", endpoint: .hostPort(host: "127.0.0.1", port: port),
                protocolVersion: ProtocolInfo.version, interfaceCount: 1
            )
            let attempt = Task { await session.connect(to: .discovered(host), timeout: 10) }
            let link = try #require(await mac.nextConnection(), "the client never connected")
            _ = try await link.expect(.connectionRole)
            _ = try await link.expect(.clientHello)
            var hello = ServerHello(serverID: Self.hostID, hostName: "Scripted Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true)
            announcing?(&hello)
            link.send(.serverHello, hello)
            await attempt.value
            try #require(await log.wait { $0.isReady }, "the session did not reach ready: \(log.phases)")
            return (link, AnsweringMac(link, answersPings: true))
        }

        private func arrives(_ mac: AnsweringMac, _ kind: MessageKind, count: Int = 1) async -> Bool {
            await waitUntil(within: 5) { mac.frames(kind).count >= count }
        }

        @Test func selectingACaptureSourceSendsItAsACommand() async throws {
            try await makeSession { mac, session, log, _, _ in
                let (_, macSide) = try await bringUp(mac, session, log)
                session.selectCaptureSource(.display(5))
                #expect(await waitUntil(within: 5) { macSide.commands.contains(.setCaptureSource(.display(5))) })
            }
        }

        @Test func aCommandSentBeforeTheSessionIsReadyIsDroppedNotQueued() async throws {
            try await makeSession { mac, session, log, _, _ in
                session.send(.requestKeyframe)
                session.sendClientState(background: false)
                let (_, macSide) = try await bringUp(mac, session, log)

                session.send(.keyDown(keyCode: 9, modifiers: []))
                #expect(await waitUntil(within: 5) { macSide.commands.contains(.keyDown(keyCode: 9, modifiers: [])) })
                #expect(!macSide.commands.contains(.requestKeyframe), "a command sent with no session was delivered later")
            }
        }

        @Test func aTerminalRequestGoesOnTheControlStreamAndIsDroppedWhenNotReady() async throws {
            try await makeSession { mac, session, log, _, _ in
                let refused = LockedBox<[String]>([])
                session.sendTerminal(.list)
                session.sendTerminal(.list) { error in refused.set(refused.value + [error.map { "\($0)" } ?? "none"]) }
                #expect(refused.value == ["\(ClientConnection.Failure.cancelled)"])

                let (_, macSide) = try await bringUp(mac, session, log)
                #expect(macSide.frames(.terminalRequest).isEmpty, "a request sent with no session reached the Mac")

                session.sendTerminal(.agents)
                let taken = LockedBox<[String]>([])
                session.sendTerminal(.create) { error in taken.set(taken.value + [error.map { "\($0)" } ?? "none"]) }
                #expect(await arrives(macSide, .terminalRequest, count: 2))
                let requests = macSide.frames(.terminalRequest).compactMap { try? MessageCodec.decode(TerminalRequest.self, from: $0.payload) }
                #expect(requests == [.agents, .create])
                #expect(await waitUntil(within: 5) { !taken.value.isEmpty })
                #expect(taken.value == ["none"], "the network took the request and the completion reported an error")
            }
        }

        @Test func pacedPiecesOfATransferAllReachTheMacThroughASmallWindow() async throws {
            try await makeSession { mac, session, log, _, _ in
                let (_, macSide) = try await bringUp(mac, session, log)
                let window = SendWindow(limit: 100)
                let id = UUID()
                for index in 0..<3 {
                    try await session.sendPaced(.writeChunk(sessionID: id, path: "/tmp/f\(index)", data: Data(), isLast: index == 2), weight: 80, through: window)
                }
                #expect(await arrives(macSide, .terminalRequest, count: 3))
            }
        }

        @Test func anAgentRequestIsSentAndSaysWhetherItHadAConnection() async throws {
            try await makeSession { mac, session, log, _, _ in
                #expect(session.sendAgent(.list) == false)
                let (_, macSide) = try await bringUp(mac, session, log)
                #expect(session.sendAgent(.list) == true)
                #expect(await arrives(macSide, .agentRequest))
                #expect(try MessageCodec.decode(AgentRequest.self, from: macSide.frames(.agentRequest)[0].payload) == .list)
            }
        }

        @Test func aSmallClipboardPictureReachesTheMacAsOneCommand() async throws {
            try await makeSession { mac, session, log, _, _ in
                let png = Data(repeating: 0x89, count: 200)
                #expect(session.pushClipboardImage(png) == false, "a picture was accepted with no session")
                let (_, macSide) = try await bringUp(mac, session, log)
                #expect(session.pushClipboardImage(png) == true)
                #expect(await waitUntil(within: 5) { macSide.commands.contains(.pushClipboardImage(png: png)) })
            }
        }

        @Test func aClipboardPictureOverTheLimitIsRefusedWithNothingSent() async throws {
            try await makeSession { mac, session, log, _, _ in
                let (_, macSide) = try await bringUp(mac, session, log)
                let tooBig = Data(count: ClipboardLimits.maxImageBytes + 1)
                #expect(session.pushClipboardImage(tooBig) == false)
                session.send(.keyDown(keyCode: 1, modifiers: []))
                #expect(await waitUntil(within: 5) { !macSide.commands.isEmpty })
                #expect(!macSide.commands.contains { if case .pushClipboardImage = $0 { return true } else { return false } })
            }
        }

        @Test func theBackgroundStateIsKeptUntilReadyAndThenSentOncePerChange() async throws {
            try await makeSession { mac, session, log, _, _ in
                session.sendClientState(background: true)
                let (_, macSide) = try await bringUp(mac, session, log)
                #expect(await arrives(macSide, .clientState), "the state asked for before ready was never sent")

                session.sendClientState(background: true)
                session.sendClientState(background: false)
                #expect(await arrives(macSide, .clientState, count: 2))
                let states = macSide.frames(.clientState).compactMap { try? MessageCodec.decode(ClientStatePayload.self, from: $0.payload).background }
                #expect(states == [true, false], "the same state was sent twice or out of order")
            }
        }

        @Test func aLiveActivityTokenIsHandedOverOnlyOnceReady() async throws {
            try await makeSession { mac, session, log, _, _ in
                let token = ActivityTokenPayload(activity: .session, pushToken: "ab12", pushToStartToken: nil, environment: .sandbox)
                #expect(session.sendActivityToken(token) == false)
                let (_, macSide) = try await bringUp(mac, session, log)
                #expect(session.sendActivityToken(token) == true)
                #expect(await arrives(macSide, .activityToken))
                #expect(try MessageCodec.decode(ActivityTokenPayload.self, from: macSide.frames(.activityToken)[0].payload) == token)
            }
        }

        @Test func disconnectingByHandTellsTheMacToForgetThePushTokenThenSaysGoodbyeBeforeClosing() async throws {
            try await makeSession { mac, session, log, _, _ in
                let (control, macSide) = try await bringUp(mac, session, log)
                session.disconnectAfterForgettingPushToken()

                #expect(await arrives(macSide, .goodbye), "the phone closed without saying goodbye")
                let requests = macSide.frames(.terminalRequest).compactMap { try? MessageCodec.decode(TerminalRequest.self, from: $0.payload) }
                #expect(requests == [.registerPushToken(Data())])
                #expect(await waitUntil(within: 5) { session.phase == .disconnected })
                #expect(log.failure == nil)
                withExtendedLifetime(control) {}
            }
        }

        @Test func disconnectingByHandWithNoReadySessionJustDisconnects() async throws {
            try await makeSession { _, session, log, _, _ in
                session.disconnectAfterForgettingPushToken()
                #expect(session.phase == .disconnected)
                #expect(log.failure == nil)
            }
        }

        @Test func aMacThatAnswersPathPingsIsAskedOnTheDatagramPathAsWellAndOneThatDoesNotIsNot() async throws {
            try await makeSession { mac, session, log, _, _ in
                let (_, macSide) = try await bringUp(mac, session, log) { $0.answersPathPings = true }
                #expect(await arrives(macSide, .pathPing), "a Mac that answers path pings was never sent one")
            }
            try await makeSession { mac, session, log, _, _ in
                let (_, macSide) = try await bringUp(mac, session, log)
                #expect(await arrives(macSide, .ping, count: 2))
                #expect(macSide.frames(.pathPing).isEmpty, "a Mac that never announced path pings was sent one it cannot decode")
            }
        }
    }
}

private final class LockedBox<Value: Sendable>: @unchecked Sendable {
    /// Guards `stored`.
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value { lock.withLock { stored } }
    func set(_ value: Value) { lock.withLock { stored = value } }
}
