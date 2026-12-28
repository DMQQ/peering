import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What a chat's news changes, and what it leaves to be done")
struct AgentRosterNewsTests {
    private let first = UUID()
    private let second = UUID()
    private let unknown = UUID()

    private func info(_ id: UUID) -> AgentSessionInfo {
        AgentSessionInfo(
            id: id, agentID: "claude", title: "Claude Code", directory: "/work/app", state: .idle, lastIndex: 0,
            model: "opus", permissionMode: .manual, createdAt: Date(timeIntervalSince1970: 100)
        )
    }

    private func roster() -> AgentRoster {
        var roster = AgentRoster()
        _ = roster.handle(.listed([info(first), info(second)], typedNames: [:]))
        return roster
    }

    @Test("a changed model is the chat's model, and nil is the CLI's own default")
    func aChangedModelIsShown() {
        var roster = roster()
        let named = roster.handle(.modelChanged(id: second, model: "sonnet"))
        #expect(roster.sessions.map(\.model) == ["opus", "sonnet"])
        #expect(named.isEmpty)

        _ = roster.handle(.modelChanged(id: second, model: nil))
        #expect(roster.sessions.map(\.model) == ["opus", nil])
    }

    @Test("a changed permission mode is the chat's mode")
    func aChangedPermissionModeIsShown() {
        var roster = roster()
        let effects = roster.handle(.permissionModeChanged(id: first, mode: .acceptEdits))

        #expect(roster.sessions.map(\.permissionMode) == [.acceptEdits, .manual])
        #expect(effects.isEmpty)
    }

    @Test("new usage is the chat's usage, and is handed on to be weighed against the limit")
    func newUsageIsKeptAndWeighed() {
        let usage = AgentUsage(inputTokens: 40, limits: [AgentUsageLimit(label: "5 hours", usedFraction: 0.9)])
        var roster = roster()
        let effects = roster.handle(.usageChanged(id: second, usage: usage))

        #expect(roster.sessions[0].usage == nil)
        #expect(roster.sessions[1].usage == usage)
        #expect(effects == [.warnNearLimit(usage, chatID: second)])
    }

    @Test("a model, a mode or usage for a chat the phone does not hold changes nothing and leaves nothing to do")
    func newsOfAnUnknownChatIsDropped() {
        var roster = roster()
        let before = roster.sessions
        let model = roster.handle(.modelChanged(id: unknown, model: "sonnet"))
        let mode = roster.handle(.permissionModeChanged(id: unknown, mode: .plan))
        let usage = roster.handle(.usageChanged(id: unknown, usage: AgentUsage(inputTokens: 1)))

        #expect(roster.sessions == before)
        #expect(model.isEmpty)
        #expect(mode.isEmpty)
        #expect(usage.isEmpty)
    }

    @Test("the messages waiting behind a turn are kept as the Mac lists them, and an empty list is no entry at all")
    func theQueueIsWhatTheMacSays() {
        var roster = roster()
        let effects = roster.handle(.queueChanged(id: first, prompts: ["then deploy", "then tag it"]))
        #expect(roster.queues == [first: ["then deploy", "then tag it"]])
        #expect(effects.isEmpty)

        _ = roster.handle(.queueChanged(id: first, prompts: []))
        #expect(roster.queues.isEmpty)
    }

    @Test("waiting messages for a chat the phone does not hold are kept all the same")
    func aQueueForAnUnknownChatIsKept() {
        var roster = roster()
        _ = roster.handle(.queueChanged(id: unknown, prompts: ["then deploy"]))

        #expect(roster.queues == [unknown: ["then deploy"]])
    }

    @Test("a failure naming a held chat is shown in that chat and ends what its changes screen waited for")
    func aFailureOfAHeldChatIsShownInIt() {
        var roster = roster()
        let effects = roster.handle(.failed(id: second, message: "The CLI stopped", routinesAwaiting: false))

        #expect(roster.sessions.map(\.failure) == [nil, "The CLI stopped"])
        #expect(effects == [.clearPendingChangesWork(chatID: second, message: "The CLI stopped")])
    }

    @Test("a failure naming a held chat is that chat's even while the routines are awaited")
    func aFailureOfAHeldChatIsNotTheRoutines() {
        var roster = roster()
        let effects = roster.handle(.failed(id: first, message: "The CLI stopped", routinesAwaiting: true))

        #expect(roster.sessions.map(\.failure) == ["The CLI stopped", nil])
        #expect(effects == [.clearPendingChangesWork(chatID: first, message: "The CLI stopped")])
    }

    @Test("a failure naming no chat while the routines are awaited is the routines' answer")
    func aNamelessFailureAnswersTheRoutines() {
        var roster = roster()
        let effects = roster.handle(.failed(id: nil, message: "No routines here", routinesAwaiting: true))

        #expect(roster.sessions.allSatisfy { $0.failure == nil })
        #expect(effects == [.failRoutines(message: "No routines here")])
    }

    @Test("a failure naming no chat with nothing awaited is a line in the session's log")
    func aNamelessFailureIsNoted() {
        var roster = roster()
        let effects = roster.handle(.failed(id: nil, message: "Could not start", routinesAwaiting: false))

        #expect(roster.sessions.allSatisfy { $0.failure == nil })
        #expect(effects == [.note("Could not start")])
    }

    @Test("a failure naming a chat the phone does not hold is filed as the routines' while they are awaited")
    func aFailureOfAnUnknownChatAnswersTheRoutines() {
        var roster = roster()
        let effects = roster.handle(.failed(id: unknown, message: "No such chat", routinesAwaiting: true))

        #expect(roster.sessions.allSatisfy { $0.failure == nil })
        #expect(effects == [
            .clearPendingChangesWork(chatID: unknown, message: "No such chat"),
            .failRoutines(message: "No such chat"),
        ])
    }

    @Test("a failure naming a chat the phone does not hold is otherwise a line in the session's log")
    func aFailureOfAnUnknownChatIsNoted() {
        var roster = roster()
        let effects = roster.handle(.failed(id: unknown, message: "No such chat", routinesAwaiting: false))

        #expect(effects == [
            .clearPendingChangesWork(chatID: unknown, message: "No such chat"),
            .note("No such chat"),
        ])
    }

    @Test("a stream event, a replay, a model, a mode and usage are each news of one chat, which must be held for them to count")
    func newsOfOneChatNeedsThatChat() {
        let event = AgentStreamEvent(index: 1, payload: .turnStarted)

        #expect(AgentRoster.chatRequired(by: .stream(sessionID: first, event: event)) == first)
        #expect(AgentRoster.chatRequired(by: .replay(sessionID: first, events: [event], isLast: true, truncatedAtFront: false)) == first)
        #expect(AgentRoster.chatRequired(by: .modelChanged(sessionID: first, model: nil)) == first)
        #expect(AgentRoster.chatRequired(by: .permissionModeChanged(sessionID: first, mode: .plan)) == first)
        #expect(AgentRoster.chatRequired(by: .usageChanged(sessionID: first, usage: AgentUsage())) == first)
    }

    @Test("every other event is acted on whether or not the chat it names is held")
    func otherEventsNeedNoChat() {
        let events: [AgentEvent] = [
            .snapshot([]),
            .created(info(first)),
            .closed(sessionID: first),
            .failed(sessionID: first, message: "The CLI stopped"),
            .queueChanged(sessionID: first, prompts: ["then deploy"]),
            .changes(sessionID: first, report: .failure("Not a repository")),
            .gitResult(sessionID: first, result: AgentGitResult(operation: .push, succeeded: true, message: "")),
            .directory(path: "/work", entries: [], truncated: false),
            .browseWaiting(path: "/work", message: "Waiting for permission"),
            .browseFailure(path: "/work", message: "No such folder"),
            .resumable([]),
            .resumablePeek(cliSessionID: "abc", events: []),
            .routines([]),
        ]

        #expect(events.allSatisfy { AgentRoster.chatRequired(by: $0) == nil })
    }
}
