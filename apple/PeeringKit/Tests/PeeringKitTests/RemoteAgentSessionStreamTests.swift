import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What a chat takes from the Mac's stream and from a replay of it")
struct RemoteAgentSessionStreamTests {
    private func session(state: AgentSessionState = .idle, model: String? = "opus") -> RemoteAgentSession {
        RemoteAgentSession(AgentSessionInfo(
            id: UUID(), agentID: "claude", title: "Claude Code", directory: "/work/app", state: state, lastIndex: 0,
            model: model, createdAt: Date(timeIntervalSince1970: 100)
        ))
    }

    private func event(_ index: UInt64, _ payload: AgentStreamEvent.Payload) -> AgentStreamEvent {
        AgentStreamEvent(index: index, payload: payload)
    }

    private func call(_ id: String) -> AgentToolCall {
        AgentToolCall(id: id, name: "Bash", title: "Run npm test")
    }

    private func prompts(in session: RemoteAgentSession) -> [String] {
        session.transcript.items.compactMap { item in
            if case .user(_, let text) = item { return text }
            return nil
        }
    }

    @Test("a live event joins the conversation, and the listing's state is kept level with the conversation's")
    func aLiveEventMovesBothStates() {
        var session = session()
        let news = session.receive(event(1, .turnStarted))

        #expect(session.transcript.state == .working)
        #expect(session.infoState == .working)
        #expect(session.transcript.lastIndex == 1)
        #expect(news == RemoteAgentSession.StreamNews(stateBefore: .idle, failureBefore: nil, resolvedApprovalID: nil))
    }

    @Test("a chat that speaks again is no longer failed, and the news says what it had failed with")
    func aLiveEventClearsTheFailure() {
        var session = session()
        session.failure = "The CLI stopped"
        let news = session.receive(event(1, .failure(message: "Out of credit")))

        #expect(session.failure == nil)
        #expect(session.transcript.state == .failed)
        #expect(news.stateBefore == .idle)
        #expect(news.failureBefore == "The CLI stopped")
    }

    @Test("the news is measured from the conversation's state, not from the listing's")
    func theEarlierStateIsTheConversations() {
        var session = session(state: .working)
        let news = session.receive(event(1, .turnStarted))

        #expect(news.stateBefore == .idle)
    }

    @Test("the CLI naming its model at the start is the chat's model, and one that names none leaves it")
    func theCLINamingItsModelChangesIt() {
        var session = session(model: "opus")
        session.receive(event(1, .sessionReady(agentID: "claude", cliSessionID: nil, model: "sonnet", directory: "/work/app")))
        #expect(session.model == "sonnet")

        session.receive(event(2, .sessionReady(agentID: "claude", cliSessionID: "abc", model: nil, directory: "/work/app")))
        #expect(session.model == "sonnet")
    }

    @Test("an approval the Mac has settled is named in the news")
    func aSettledApprovalIsNamed() {
        var session = session()
        session.receive(event(1, .approvalRequested(approvalID: "a1", call: call("t1"), reason: nil)))
        let news = session.receive(event(2, .approvalResolved(approvalID: "a1", decision: .allow)))

        #expect(news.stateBefore == .awaitingApproval)
        #expect(news.resolvedApprovalID == "a1")
        #expect(session.transcript.state == .working)
    }

    @Test("an approval settled inside a sub-agent is not named")
    func aSubAgentsSettledApprovalIsNotNamed() {
        var session = session()
        let news = session.receive(event(1, .child(parentCallID: "t1", event: .approvalResolved(approvalID: "a1", decision: .deny))))

        #expect(news.resolvedApprovalID == nil)
    }

    @Test("an event the conversation already holds adds nothing to it, yet still clears the failure, names its approval and its model")
    func anEventAlreadyAppliedStillSettlesTheChat() {
        var session = session(model: "opus")
        session.receive(event(1, .userPrompt(text: "hello")))
        session.receive(event(2, .turnStarted))
        let read = session.transcript
        session.failure = "The CLI stopped"

        let approval = session.receive(event(2, .approvalResolved(approvalID: "a1", decision: .allow)))
        session.receive(event(1, .sessionReady(agentID: "claude", cliSessionID: nil, model: "sonnet", directory: "/work/app")))

        #expect(session.transcript == read)
        #expect(session.failure == nil)
        #expect(approval.resolvedApprovalID == "a1")
        #expect(session.model == "sonnet")
    }

    @Test("a chat never read that the Mac listed as working reads idle after a live event that says nothing of work")
    func aNeverReadChatTakesItsTailsState() {
        var session = session(state: .working)
        session.receive(event(41, .notice(text: "Compacted the conversation")))

        #expect(!session.isLoaded)
        #expect(session.infoState == .idle)
        #expect(session.state == .idle)
    }

    @Test("a replay from the first event is the whole conversation, so what is held is replaced and not doubled")
    func aReplayFromTheStartReplacesWhatIsHeld() {
        var session = session()
        session.receive(event(1, .userPrompt(text: "hello")))

        session.receive(replay: [event(1, .userPrompt(text: "hello")), event(2, .turnStarted)], truncatedAtFront: false)

        #expect(prompts(in: session) == ["hello"])
        #expect(session.transcript.lastIndex == 2)
        #expect(session.transcript.state == .working)
        #expect(session.isLoaded)
    }

    @Test("what was missed while away is put back in order when something newer arrives before it")
    func aLiveEventBeforeTheReplayDoesNotHideWhatWasMissed() {
        var session = session()
        session.receive(replay: [event(1, .userPrompt(text: "one"))], truncatedAtFront: false)
        session.receive(event(5, .userPrompt(text: "five")))
        #expect(prompts(in: session) == ["one", "five"])

        session.receive(replay: [event(2, .userPrompt(text: "two")), event(3, .userPrompt(text: "three"))], truncatedAtFront: false)
        session.receive(event(6, .userPrompt(text: "six")))
        session.receive(replay: [event(4, .userPrompt(text: "four")), event(5, .userPrompt(text: "five"))], truncatedAtFront: false)

        #expect(prompts(in: session) == ["one", "two", "three", "four", "five", "six"])
        #expect(session.transcript.lastIndex == 6)
        #expect(session.historyIndex == 6)
    }

    @Test("a long chat never read here gets its earlier part though its newest event came first")
    func aCutReplayAfterALiveEventIsNotDropped() {
        var session = session()
        session.receive(event(90, .userPrompt(text: "newest")))
        session.receive(replay: [event(40, .userPrompt(text: "earlier")), event(89, .userPrompt(text: "later"))], truncatedAtFront: true)

        #expect(prompts(in: session) == ["earlier", "later", "newest"])
        #expect(session.transcript.truncatedAtFront)
    }

    @Test("while something is missing, history is asked for from before it")
    func aGapIsAskedForFromItsStart() {
        var session = session()
        session.receive(replay: [event(1, .userPrompt(text: "one"))], truncatedAtFront: false)
        session.receive(event(5, .userPrompt(text: "five")))
        #expect(session.historyIndex == 1)
    }

    @Test("a replay from later on is added to what is held, without what is already there")
    func aLaterReplayIsAddedOn() {
        var session = session()
        session.receive(replay: [event(1, .userPrompt(text: "hello")), event(2, .turnStarted)], truncatedAtFront: false)

        session.receive(replay: [event(2, .turnStarted), event(3, .userPrompt(text: "and then"))], truncatedAtFront: false)

        #expect(prompts(in: session) == ["hello", "and then"])
        #expect(session.transcript.lastIndex == 3)
    }

    @Test("a replay the Mac could not start from the beginning says so, and one that could does not")
    func aTruncatedReplayIsMarked() {
        var cut = session()
        cut.receive(replay: [event(40, .userPrompt(text: "mid story"))], truncatedAtFront: true)
        #expect(cut.transcript.truncatedAtFront)

        var whole = session()
        whole.receive(replay: [event(1, .userPrompt(text: "hello"))], truncatedAtFront: false)
        #expect(!whole.transcript.truncatedAtFront)
    }

    @Test("an empty replay still marks the chat read, so its own state is the conversation's from then on")
    func anEmptyReplayMarksTheChatRead() {
        var session = session(state: .working)
        session.receive(replay: [], truncatedAtFront: false)

        #expect(session.isLoaded)
        #expect(session.state == .idle)
    }

    @Test("a replay leaves the failure the chat shows and the state the listing gave")
    func aReplayLeavesTheFailureAndTheListingsState() {
        var session = session(state: .working)
        session.failure = "The CLI stopped"
        session.receive(replay: [event(1, .userPrompt(text: "hello"))], truncatedAtFront: false)

        #expect(session.failure == "The CLI stopped")
        #expect(session.infoState == .working)
    }

    @Test("a peek is the end of a conversation as a read chat of its own, under an id nothing else knows")
    func aPeekIsAReadChat() {
        let events = [event(1, .userPrompt(text: "hello")), event(2, .textFinal(text: "Hi."))]
        let peek = RemoteAgentSession.peek(of: events)
        let again = RemoteAgentSession.peek(of: events)

        #expect(peek.isLoaded)
        #expect(peek.transcript.items.count == 2)
        #expect(peek.title.isEmpty)
        #expect(peek.directory.isEmpty)
        #expect(peek.state == .idle)
        #expect(peek.id != again.id)
    }

    @Test("a peek is labelled as Claude's whichever CLI the conversation belongs to, and an empty one is an empty read chat")
    func aPeekIsAlwaysLabelledClaude() {
        let peek = RemoteAgentSession.peek(of: [])

        #expect(peek.agentID == "claude")
        #expect(peek.isLoaded)
        #expect(peek.isEmpty)
    }
}
