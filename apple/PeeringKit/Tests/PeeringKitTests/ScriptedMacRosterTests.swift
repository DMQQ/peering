import Foundation
import RemoteCore
import RemoteCoreTestSupport
import Testing

@testable import PeeringKit

extension ScriptedMacSessionTests {
    @Suite("What the Mac says about its shells and chats reaches the rosters")
    struct Rosters {
        private func withPhone(_ body: (MacLink, AnsweringMac, PhoneRosters) async throws -> Void) async throws {
            try await ScriptedMacBench.run { bench in
                let phone = PhoneRosters()
                let wire = bench.makeWire { phone.apply($0) }
                defer { wire.disconnect() }
                phone.attach(wire)
                let (link, macSide) = try await bench.bringUp(wire)
                try await body(link, macSide, phone)
            }
        }

        private func asks(_ macSide: AnsweringMac) -> [AgentRequest] {
            macSide.frames(.agentRequest).compactMap { try? MessageCodec.decode(AgentRequest.self, from: $0.payload) }
        }

        @Test("a listing, a new shell, its output and a closed shell arrive in order and leave the new shell in front")
        func theMacsShellsReachTheRoster() async throws {
            try await withPhone { link, _, phone in
                let listed = TerminalSessionInfo(id: UUID(), name: "zsh", isRunning: true)
                let opened = TerminalSessionInfo(id: UUID(), name: "build", isRunning: true)
                link.send(.terminalEvent, TerminalEvent.snapshot([listed]))
                link.send(.terminalEvent, TerminalEvent.created(opened))
                link.send(.terminalEvent, TerminalEvent.output(sessionID: opened.id, data: Data("compiling\n".utf8)))
                link.send(.terminalEvent, TerminalEvent.closed(sessionID: listed.id))

                let closed = await waitUntil(within: 5) { phone.read { $0.shellEffects.contains(.note(.closed(name: "zsh"))) } }
                try #require(closed, "the closed shell never reached the roster")
                phone.read { state in
                    #expect(state.shells.terminals.map(\.id) == [opened.id])
                    #expect(state.shells.selectedID == opened.id)
                    #expect(state.shells.newID == opened.id)
                    #expect(state.shells.terminals.first?.output == Data("compiling\n".utf8))
                    #expect(state.shellEffects == [
                        .note(.opened(name: "build")), .forgetBrowsing(terminalID: listed.id), .note(.closed(name: "zsh")),
                    ])
                }
            }
        }

        @Test("a listed chat is asked for over the wire, the Mac's replay loads it, and closing it empties the roster")
        func aListedChatIsLoadedThroughTheWire() async throws {
            try await withPhone { link, macSide, phone in
                let chat = AgentSessionInfo(
                    id: UUID(), agentID: "claude", title: "Fix login", directory: "/work/app", state: .idle, lastIndex: 2,
                    createdAt: Date(timeIntervalSince1970: 100)
                )
                link.send(.agentEvent, AgentEvent.snapshot([chat]))
                let asked = await waitUntil(within: 5) { asks(macSide).contains(.history(sessionID: chat.id, since: 0)) }
                try #require(asked, "the phone never asked for the conversation: \(asks(macSide))")
                #expect(asks(macSide).count == 1)

                link.send(.agentEvent, AgentEvent.replay(
                    sessionID: chat.id,
                    events: [
                        AgentStreamEvent(index: 1, payload: .userPrompt(text: "Fix the login")),
                        AgentStreamEvent(index: 2, payload: .textFinal(text: "Done.")),
                    ],
                    isLast: true, truncatedAtFront: false
                ))
                let loaded = await waitUntil(within: 5) { phone.read { $0.chats.sessions.first?.isLoaded == true } }
                try #require(loaded, "the replay never reached the chat")
                phone.read { state in
                    #expect(state.chats.hasListing)
                    #expect(state.chats.selectedID == chat.id)
                    #expect(state.chats.sessions.map(\.title) == ["Fix login"])
                    #expect(state.chats.sessions.first?.transcript.lastIndex == 2)
                    #expect(state.chatEffects == [
                        .keepNames(only: [chat.id]), .ensureHistory(chatID: chat.id), .sendAwayControls(chatIDs: [chat.id]),
                    ])
                }

                link.send(.agentEvent, AgentEvent.closed(sessionID: chat.id))
                #expect(await waitUntil(within: 5) { phone.read { $0.chatEffects.last == .forgetChat(chatID: chat.id) } })
                #expect(phone.read { $0.chats.sessions.isEmpty })
            }
        }
    }
}
