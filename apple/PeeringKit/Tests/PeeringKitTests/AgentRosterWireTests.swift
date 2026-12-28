import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What each of the Mac's agent events asks of the chats")
struct AgentRosterWireTests {
    private typealias Step = AgentRoster.Step

    private let temporary = TemporaryDefaults()
    private let chat = UUID()
    private let other = UUID()

    private func info(_ id: UUID, title: String = "Claude Code") -> AgentSessionInfo {
        AgentSessionInfo(
            id: id, agentID: "claude", title: title, directory: "/work/app", state: .idle, lastIndex: 0,
            createdAt: Date(timeIntervalSince1970: 100)
        )
    }

    private func names() -> AgentChatNames {
        AgentChatNames(defaults: temporary.make(), hostKey: "mac")
    }

    private func step(for event: AgentEvent, routinesAwaiting: Bool = false) -> Step? {
        AgentRoster.step(for: event, typedNames: names(), routinesAwaiting: routinesAwaiting)
    }

    private func roster() -> AgentRoster {
        var roster = AgentRoster()
        _ = roster.handle(.listed([info(chat)], typedNames: [:]))
        return roster
    }

    @Test("a listing and a new chat move the roster under the names typed on this phone")
    func listingsCarryTheTypedNames() {
        let typed = names()
        typed.setName("Release notes", for: chat)

        #expect(
            AgentRoster.step(for: .snapshot([info(chat), info(other)]), typedNames: typed, routinesAwaiting: false)
                == .move(.listed([info(chat), info(other)], typedNames: [chat: "Release notes"]))
        )
        #expect(
            AgentRoster.step(for: .created(info(chat)), typedNames: typed, routinesAwaiting: false)
                == .move(.created(info(chat), typedName: "Release notes"))
        )
        #expect(
            AgentRoster.step(for: .created(info(other)), typedNames: typed, routinesAwaiting: false)
                == .move(.created(info(other), typedName: nil))
        )
    }

    @Test("a model, usage, a permission mode, a queue and a close move the roster with what the Mac sent")
    func aChatsNewsMovesTheRoster() {
        let usage = AgentUsage(inputTokens: 40)

        #expect(step(for: .modelChanged(sessionID: chat, model: "opus")) == .move(.modelChanged(id: chat, model: "opus")))
        #expect(step(for: .usageChanged(sessionID: chat, usage: usage)) == .move(.usageChanged(id: chat, usage: usage)))
        #expect(
            step(for: .permissionModeChanged(sessionID: chat, mode: .plan)) == .move(.permissionModeChanged(id: chat, mode: .plan))
        )
        #expect(step(for: .queueChanged(sessionID: chat, prompts: ["next"])) == .move(.queueChanged(id: chat, prompts: ["next"])))
        #expect(step(for: .closed(sessionID: chat)) == .move(.closed(id: chat)))
    }

    @Test("a failure is told whether the routines were waiting for an answer")
    func aFailureCarriesWhetherRoutinesWereAwaited() {
        #expect(
            step(for: .failed(sessionID: nil, message: "No routines"), routinesAwaiting: true)
                == .move(.failed(id: nil, message: "No routines", routinesAwaiting: true))
        )
        #expect(
            step(for: .failed(sessionID: chat, message: "Stopped"))
                == .move(.failed(id: chat, message: "Stopped", routinesAwaiting: false))
        )
    }

    @Test("a live event and a replay are steps of their own, and a replay drops the mark of its last piece")
    func aStreamEventAndAReplayAreNotRosterEvents() {
        let said = AgentStreamEvent(index: 3, payload: .textFinal(text: "Done."))

        #expect(step(for: .stream(sessionID: chat, event: said)) == .stream(chatID: chat, said))
        #expect(
            step(for: .replay(sessionID: chat, events: [said], isLast: false, truncatedAtFront: true))
                == .replay(chatID: chat, [said], truncatedAtFront: true)
        )
    }

    @Test("the folder picker, changes, git, GitHub, the Mac's own conversations and routines ask nothing of the chats")
    func whatIsNotAboutChatsIsNoStep() {
        let others: [AgentEvent] = [
            .directory(path: "/work", entries: [], truncated: false),
            .browseFailure(path: "/work", message: "denied"),
            .browseWaiting(path: "/work", message: "Waiting for permission"),
            .changes(sessionID: chat, report: AgentChangesReport(isRepository: false, files: [], paths: [], truncated: false)),
            .gitResult(sessionID: chat, result: AgentGitResult(operation: .commit, succeeded: true, message: "")),
            .github(sessionID: chat, report: .failure("no gh")),
            .githubResult(sessionID: chat, result: AgentGitHubResult(action: .createPullRequest(draft: true), succeeded: false, message: "")),
            .resumable([]),
            .resumablePeek(cliSessionID: "abc", events: []),
            .routines([]),
        ]

        for event in others { #expect(step(for: event) == nil) }
    }

    @Test("taking a live event on a chat never read applies it and asks for the conversation")
    func aLiveEventOnAnUnreadChatAsksForItsConversation() {
        var roster = roster()

        let effects = roster.take(.stream(chatID: chat, AgentStreamEvent(index: 7, payload: .textFinal(text: "Done."))))

        #expect(roster.sessions.first?.transcript.lastIndex == 7)
        #expect(effects == [.ensureHistory(chatID: chat)])
    }

    @Test("taking a replay loads the chat, marks its ask answered, and a live event after it leaves nothing to do")
    func aReplayLoadsTheChat() {
        var roster = roster()

        let loaded = roster.take(.replay(
            chatID: chat, [AgentStreamEvent(index: 1, payload: .userPrompt(text: "Fix the login"))], truncatedAtFront: false
        ))
        let live = roster.take(.stream(chatID: chat, AgentStreamEvent(index: 2, payload: .textFinal(text: "Done."))))

        #expect(loaded.isEmpty)
        #expect(live.isEmpty)
        #expect(roster.sessions.first?.isLoaded == true)
        #expect(roster.sessions.first?.transcript.lastIndex == 2)
        let askedAgain = roster.historyRequests.claim(chat, isLoaded: false, wireIsUp: true)
        #expect(!askedAgain)
    }

    @Test("a live event and a replay for a chat the phone does not hold change nothing")
    func newsOfAnUnknownChatIsDropped() {
        var roster = roster()
        let before = roster.sessions

        let live = roster.take(.stream(chatID: other, AgentStreamEvent(index: 1, payload: .textFinal(text: "Stray"))))
        let replay = roster.take(.replay(chatID: other, [], truncatedAtFront: false))

        #expect(live.isEmpty)
        #expect(replay.isEmpty)
        #expect(roster.sessions.map(\.id) == before.map(\.id))
        let stillUnasked = roster.historyRequests.claim(other, isLoaded: false, wireIsUp: true)
        #expect(stillUnasked)
    }

    @Test("taking a move is handling its event")
    func takingAMoveHandlesTheEvent() {
        var roster = roster()

        let effects = roster.take(.move(.closed(id: chat)))

        #expect(roster.sessions.isEmpty)
        #expect(effects == [.forgetChat(chatID: chat)])
    }
}
