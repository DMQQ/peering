import Foundation
import RemoteCore
import RemoteCoreTestSupport
import Testing

@testable import PeeringKit

extension PhoneRosters {
    /// Reads `wire`'s events in one task until the wire ends, as the app's one reader per wire does, so they are applied in the order the wire reported them.
    func follow(_ wire: ClientSession) {
        attach(wire)
        let events = wire.events
        Task { [weak self] in
            for await event in events { self?.apply(event) }
        }
    }
}

extension ScriptedMacSessionTests {
    @Suite("One reader of a wire's events applies them in the order the Mac sent them")
    struct EventOrder {
        @Test("round after round, shells that open, print and close and a chat's replay in pieces leave the rosters as the order of sending would")
        func aBurstIsAppliedInTheOrderItWasSent() async throws {
            try await ScriptedMacBench.run { bench in
                let phone = PhoneRosters()
                let wire = bench.makeWire { _ in }
                defer { wire.disconnect() }
                phone.follow(wire)
                let (link, _) = try await bench.bringUp(wire)

                let rounds = 40
                let chat = AgentSessionInfo(
                    id: UUID(), agentID: "claude", title: "Fix login", directory: "/work/app", state: .idle, lastIndex: 0,
                    createdAt: Date(timeIntervalSince1970: 100)
                )
                let log = TerminalSessionInfo(id: UUID(), name: "log", isRunning: true)
                link.send(.agentEvent, AgentEvent.snapshot([chat]))
                link.send(.terminalEvent, TerminalEvent.created(log))
                var effects: [TerminalRoster.Effect] = [.note(.opened(name: "log"))]
                for round in 1...rounds {
                    let shell = TerminalSessionInfo(id: UUID(), name: "shell \(round)", isRunning: true)
                    link.send(.terminalEvent, TerminalEvent.created(shell))
                    link.send(.terminalEvent, TerminalEvent.output(sessionID: log.id, data: Data("\(round),".utf8)))
                    link.send(.terminalEvent, TerminalEvent.closed(sessionID: shell.id))
                    effects += [.note(.opened(name: shell.name)), .forgetBrowsing(terminalID: shell.id), .note(.closed(name: shell.name))]
                    link.send(.agentEvent, AgentEvent.replay(
                        sessionID: chat.id,
                        events: [AgentStreamEvent(index: UInt64(round), payload: .userPrompt(text: "ask \(round)"))],
                        isLast: round == rounds, truncatedAtFront: false
                    ))
                }

                let arrived = await waitUntil(within: 20) {
                    phone.read { $0.shellEffects.count >= effects.count && $0.chats.sessions.first?.transcript.lastIndex == UInt64(rounds) }
                }
                try #require(arrived, "the burst never arrived whole")
                phone.read { state in
                    #expect(state.shellEffects == effects)
                    #expect(state.shells.terminals.map(\.id) == [log.id])
                    #expect(state.shells.terminals.first?.output == Data((1...rounds).map { "\($0)," }.joined().utf8))
                    let asked = state.chats.sessions.first?.transcript.items.compactMap { item -> String? in
                        if case .user(_, let text) = item { return text } else { return nil }
                    }
                    #expect(asked == (1...rounds).map { "ask \($0)" })
                }
            }
        }
    }
}
