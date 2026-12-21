import Foundation
import Network
import Testing

@testable import RemoteCore

private final class EventTape: @unchecked Sendable {
    /// Guards `events`.
    private let lock = NSLock()
    private var events: [ClientSession.Event] = []

    func record(_ event: ClientSession.Event) { lock.withLock { events.append(event) } }

    func first<T>(_ pick: (ClientSession.Event) -> T?) -> T? {
        lock.withLock { events.lazy.compactMap(pick).first }
    }

    func count(_ matches: (ClientSession.Event) -> Bool) -> Int {
        lock.withLock { events.filter(matches).count }
    }

    func wait<T>(within seconds: TimeInterval = 5, for pick: @escaping (ClientSession.Event) -> T?) async -> T? {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if let found = first(pick) { return found }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return first(pick)
    }
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint.
    @Suite("What a ready session does with what the Mac sends")
    struct ClientSessionReadyFrames {
        private static let hostID = "frames-mac"

        private func withReadySession(
            _ body: (MacLink, ClientSession, EventTape) async throws -> Void
        ) async throws {
            let pins = TestPins()
            defer { pins.destroy() }
            try await withTestEnds { client, macIdentity in
                #expect(pins.store.record(hostID: Self.hostID, publicKey: macIdentity.publicKeyBytes))
                let mac = try ScriptedMac(identity: macIdentity)
                await mac.start()
                defer { mac.stop() }
                let tape = EventTape()
                let session = ClientSession(identity: client, clientID: "phone-1", clientName: "Test iPhone", pins: pins.store, onEvent: { tape.record($0) })
                defer { session.disconnect() }

                let port = try #require(NWEndpoint.Port(rawValue: mac.port))
                let host = DiscoveredHost(
                    id: Self.hostID, name: "Scripted Mac", endpoint: .hostPort(host: "127.0.0.1", port: port),
                    protocolVersion: ProtocolInfo.version, interfaceCount: 1
                )
                let attempt = Task { await session.connect(to: .discovered(host), timeout: 10) }
                let link = try #require(await mac.nextConnection(), "the client never connected")
                try await greet(link, serverID: Self.hostID, alreadyPaired: true)
                await attempt.value
                try #require(await waitUntil(within: 5) { session.isReady }, "the session did not reach ready")
                try await body(link, session, tape)
            }
        }

        /// A sentinel sent after the frame under test: when it arrives, everything before it has been handled.
        private func settle(_ link: MacLink, _ tape: EventTape) async -> Bool {
            link.send(.textFocus, TextFocus(isEditable: true))
            let before = tape.count { if case .textFocus = $0 { return true } else { return false } }
            return await waitUntil(within: 5) {
                tape.count { if case .textFocus = $0 { return true } else { return false } } > before
            }
        }

        @Test func aCatalogFromTheMacIsKeptAndReported() async throws {
            try await withReadySession { link, session, tape in
                let catalog = CaptureCatalog(displays: [CaptureSourceDescriptor(kind: .display, title: "Built-in", source: .display(1), pixelSize: CGSize(width: 100, height: 50))])
                link.send(.catalog, catalog)

                let reported = await tape.wait { if case .catalog(let value) = $0 { return value } else { return nil } }
                #expect(reported == catalog)
                #expect(session.catalog == catalog)
            }
        }

        @Test func aCatalogThatCannotBeReadIsDroppedAndTheSessionStays() async throws {
            try await withReadySession { link, session, tape in
                link.send(Frame(kind: .catalog, payload: Data("junk".utf8)))
                #expect(await settle(link, tape))
                #expect(session.catalog == nil)
                #expect(session.isReady)
            }
        }

        @Test func aNoticeIsReportedAndAnUnreadableOneClearsTheCaptionWithoutEndingTheSession() async throws {
            try await withReadySession { link, session, tape in
                let notice = NoticePayload(message: "The Mac is locked.", symbol: "lock", lockedDisplayID: 3, code: "locked")
                link.send(.notice, notice)
                let reported = await tape.wait { if case .remoteNotice(let value) = $0 { return value } else { return nil } }
                #expect(reported == notice)

                link.send(Frame(kind: .notice, payload: Data("junk".utf8)))
                #expect(await settle(link, tape))
                #expect(tape.count { if case .remoteNotice(nil) = $0 { return true } else { return false } } == 1)
                #expect(session.isReady)
            }
        }

        @Test func theMacStoppingHostingIsAnnouncedBeforeTheSessionFailsWithItsSentence() async throws {
            try await withReadySession { link, session, tape in
                link.send(.error, ErrorPayload(code: ErrorPayload.hostStoppedCode, message: "Hosting was stopped on the Mac."))

                #expect(await waitUntil(within: 5) { session.failureReason != nil })
                #expect(tape.count { if case .hostStopped = $0 { return true } else { return false } } == 1)
                #expect(session.phase == .failed("Hosting was stopped on the Mac."))
                #expect(session.failureReason == .hostReportedError)
            }
        }

        @Test func anErrorTheMacExplainsFailsTheSessionWithoutAHostStoppedEvent() async throws {
            try await withReadySession { link, session, tape in
                link.send(.error, ErrorPayload(code: "other", message: "Screen recording was turned off."))

                #expect(await waitUntil(within: 5) { session.failureReason != nil })
                #expect(session.phase == .failed("Screen recording was turned off."))
                #expect(tape.count { if case .hostStopped = $0 { return true } else { return false } } == 0)
            }
        }

        @Test func anErrorThatCannotBeReadStillEndsTheSessionWithAGenericSentence() async throws {
            try await withReadySession { link, session, _ in
                link.send(Frame(kind: .error, payload: Data("junk".utf8)))

                #expect(await waitUntil(within: 5) { session.failureReason != nil })
                #expect(session.phase == .failed("The Mac reported an error."))
                #expect(session.failureReason == .hostReportedError)
            }
        }

        @Test func theMacsSmallStatusFramesReachTheApp() async throws {
            try await withReadySession { link, _, tape in
                link.send(.textFocus, TextFocus(isEditable: false))
                link.send(.frontmostApp, FrontmostApp(name: "Notes", bundleIdentifier: "com.apple.Notes"))
                link.send(.fieldState, FieldState(text: "hello", selectionLocation: 2, selectionLength: 1, caret: nil))
                link.send(.pointerReport, NormalizedPoint(x: 0.25, y: 0.75))
                link.send(Frame(kind: .wallpaper, payload: Data("jpeg".utf8)))

                #expect(await tape.wait { if case .frontmostApp(let app) = $0 { return app.name } else { return nil } } == "Notes")
                #expect(await tape.wait { if case .fieldState(let state) = $0 { return state.text } else { return nil } } == "hello")
                #expect(await tape.wait { if case .pointer(let point) = $0 { return point } else { return nil } } == NormalizedPoint(x: 0.25, y: 0.75))
                #expect(await tape.wait { if case .wallpaper(let data) = $0 { return data } else { return nil } } == Data("jpeg".utf8))
                #expect(await tape.wait { if case .textFocus(let focus) = $0 { return focus.isEditable } else { return nil } } == false)
            }
        }

        @Test func theMacsSettingsReachTheAppAndAChangeAskedForReachesTheMac() async throws {
            try await withReadySession { link, session, tape in
                link.send(.hostSettings, HostSettings(captureFrameRate: 30, keepMacAwake: true, lidCloseRuleInstalled: false))
                let shown = await tape.wait { if case .hostSettings(let settings) = $0 { return settings } else { return nil } }
                #expect(shown == HostSettings(captureFrameRate: 30, keepMacAwake: true, lidCloseRuleInstalled: false))

                session.send(.setHostSettings(HostSettings(largerText: true)))
                var asked: HostSettings?
                for _ in 0..<20 where asked == nil {
                    guard let frame = await link.next(within: 5), frame.kind == .command else { continue }
                    if case .setHostSettings(let patch)? = try? MessageCodec.decode(RemoteCommand.self, from: frame.payload) { asked = patch }
                }
                #expect(asked == HostSettings(largerText: true))
            }
        }

        @Test func aSettingsFrameThatCannotBeReadIsDroppedAndTheSessionStays() async throws {
            try await withReadySession { link, session, tape in
                link.send(Frame(kind: .hostSettings, payload: Data("junk".utf8)))
                #expect(await settle(link, tape))
                #expect(session.isReady)
                #expect(tape.count { if case .hostSettings = $0 { return true } else { return false } } == 0)
            }
        }

        @Test func aPointerOnAnotherDisplayIsPinnedToTheEdgeOfThePicture() async throws {
            try await withReadySession { link, _, tape in
                link.send(.pointerReport, NormalizedPoint(x: 0.4, y: -0.6))

                #expect(await tape.wait { if case .pointer(let point) = $0 { return point } else { return nil } } == NormalizedPoint(x: 0.4, y: 0))
            }
        }

        @Test func aStatusFrameThatCannotBeReadIsDroppedAndTheSessionStays() async throws {
            try await withReadySession { link, session, tape in
                for kind in [MessageKind.frontmostApp, .fieldState, .pointerReport, .terminalEvent, .agentEvent, .fileOffer, .previewEvent, .clipboardContent] {
                    link.send(Frame(kind: kind, payload: Data("junk".utf8)))
                }
                #expect(await settle(link, tape))
                #expect(session.isReady)
                for event in [tape.count { if case .frontmostApp = $0 { return true } else { return false } },
                              tape.count { if case .fieldState = $0 { return true } else { return false } },
                              tape.count { if case .pointer = $0 { return true } else { return false } },
                              tape.count { if case .terminal = $0 { return true } else { return false } },
                              tape.count { if case .agent = $0 { return true } else { return false } },
                              tape.count { if case .clipboard = $0 { return true } else { return false } }] {
                    #expect(event == 0, "an unreadable frame was reported as an event")
                }
            }
        }

        @Test func terminalAndAgentEventsAreHandedToTheApp() async throws {
            try await withReadySession { link, _, tape in
                link.send(.terminalEvent, TerminalEvent.agents(installed: ["claude"]))
                link.send(.agentEvent, AgentEvent.snapshot([]))

                let terminal = await tape.wait { if case .terminal(let event) = $0 { return event } else { return nil } }
                #expect(terminal == .agents(installed: ["claude"]))
                let agent = await tape.wait { if case .agent(let event) = $0 { return event } else { return nil } }
                #expect(agent == .snapshot([]))
            }
        }

        @Test func aClipboardThatFitsOneFrameIsReported() async throws {
            try await withReadySession { link, _, tape in
                link.send(.clipboardContent, ClipboardPayload.text("short"))
                let whole = await tape.wait { if case .clipboard(let payload) = $0 { return payload } else { return nil } }
                #expect(whole == .text("short"))
            }
        }

        @Test func aReadySessionAnswersWhatTheAppAsksItAboutTheMacAndItself() async throws {
            try await withReadySession { _, session, _ in
                #expect(session.serverHello?.serverID == Self.hostID)
                #expect(session.millisecondsToReady != nil)
                #expect(session.failureDiagnosis == nil)
                #expect(session.failureReason == nil && session.failureCause == nil)
                #expect(session.datagramCounts == ClientSession.DatagramCounts(received: 0, fromPeer: 0, refused: 0, pictures: 0))
                #expect(session.isOnQuic)

                session.videoFallbackEnabled = true
                #expect(session.videoFallbackEnabled)
                session.videoFallbackEnabled = false
                #expect(!session.videoFallbackEnabled)

                session.abandonBecauseNetworkLeft()
                #expect(session.failureDiagnosis != nil, "a failed session kept no diagnosis")
                #expect(session.millisecondsToReady != nil || session.phase != .ready)
            }
        }

        @Test func aFrameAReadySessionHasNoUseForIsIgnored() async throws {
            try await withReadySession { link, session, tape in
                link.send(Frame(kind: .clientHello))
                link.send(Frame(kind: .pathPong))
                link.send(Frame(kind: .videoKey, payload: Data("junk".utf8)))
                link.send(Frame(kind: .stream, payload: Data("junk".utf8)))
                #expect(await settle(link, tape))
                #expect(session.isReady)
                #expect(session.failureReason == nil)
            }
        }
    }
}
