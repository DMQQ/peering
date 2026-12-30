import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Which chats the phone holds, and which is in front")
struct AgentRosterListTests {
    private typealias Effect = AgentRoster.Effect

    private let first = UUID()
    private let second = UUID()

    private func info(
        _ id: UUID, _ title: String = "Claude Code", state: AgentSessionState = .idle, model: String? = nil,
        usage: AgentUsage? = nil
    ) -> AgentSessionInfo {
        AgentSessionInfo(
            id: id, agentID: "claude", title: title, directory: "/work/app", state: state, lastIndex: 0,
            model: model, usage: usage, createdAt: Date(timeIntervalSince1970: 100)
        )
    }

    private func roster(_ ids: UUID...) -> AgentRoster {
        var roster = AgentRoster()
        _ = roster.handle(.listed(ids.map { info($0) }, typedNames: [:]))
        return roster
    }

    private func event(_ index: UInt64, _ payload: AgentStreamEvent.Payload) -> AgentStreamEvent {
        AgentStreamEvent(index: index, payload: payload)
    }

    @Test("the first listing puts its first chat in front, asks for that chat's conversation and tells the Mac what it does not keep")
    func aListingSelectsItsFirstChat() {
        var roster = AgentRoster()
        let effects = roster.handle(.listed([info(first, "Fix login"), info(second, "Write tests", state: .working)], typedNames: [:]))

        #expect(roster.hasListing)
        #expect(roster.sessions.map(\.title) == ["Fix login", "Write tests"])
        #expect(roster.sessions.map(\.state) == [.idle, .working])
        #expect(roster.selectedID == first)
        #expect(roster.newID == nil)
        #expect(effects == [
            .keepNames(only: [first, second]),
            .ensureHistory(chatID: first),
            .sendAwayControls(chatIDs: [first, second]),
        ])
    }

    @Test("an empty listing is still a listing, with no chat in front and none asked for")
    func anEmptyListingIsAListing() {
        var roster = roster(first)
        let effects = roster.handle(.listed([], typedNames: [:]))

        #expect(roster.hasListing)
        #expect(roster.sessions.isEmpty)
        #expect(roster.selectedID == nil)
        #expect(effects == [.keepNames(only: []), .sendAwayControls(chatIDs: [])])
    }

    @Test("a listing leaves the chat in front where it is while the Mac still has it, and moves to its first when it does not")
    func aListingKeepsTheSelectionWhileItIsListed() {
        var roster = roster(first, second)
        roster.selectedID = second
        _ = roster.handle(.listed([info(first), info(second)], typedNames: [:]))
        #expect(roster.selectedID == second)

        let effects = roster.handle(.listed([info(first)], typedNames: [:]))
        #expect(roster.selectedID == first)
        #expect(effects.contains(.ensureHistory(chatID: first)))
    }

    @Test("a listing keeps the conversation already read and asks only for what was missed")
    func aListingKeepsWhatWasRead() {
        var roster = roster(first, second)
        roster.selectedID = second
        roster.sessions[0].receive(replay: [event(1, .userPrompt(text: "hello")), event(2, .turnStarted)], truncatedAtFront: false)
        let read = roster.sessions[0].transcript

        let effects = roster.handle(.listed([info(first), info(second)], typedNames: [:]))

        #expect(roster.sessions[0].transcript == read)
        #expect(roster.sessions[0].isLoaded)
        #expect(!roster.sessions[1].isLoaded)
        #expect(effects == [
            .keepNames(only: [first, second]),
            .loadHistory(chatID: first, since: 2),
            .ensureHistory(chatID: second),
            .sendAwayControls(chatIDs: [first, second]),
        ])
    }

    @Test("a read chat in front is topped up and also named for a first ask, which the app declines for a chat it has read")
    func aReadChatInFrontIsNamedTwice() {
        var roster = roster(first)
        roster.sessions[0].receive(replay: [event(1, .turnStarted)], truncatedAtFront: false)

        let effects = roster.handle(.listed([info(first)], typedNames: [:]))

        #expect(effects == [
            .keepNames(only: [first]),
            .loadHistory(chatID: first, since: 1),
            .ensureHistory(chatID: first),
            .sendAwayControls(chatIDs: [first]),
        ])
    }

    @Test("a listing replaces what the Mac says of a chat, and with it the failure the chat showed")
    func aListingReplacesWhatTheMacSays() {
        var roster = roster(first)
        roster.sessions[0].failure = "The CLI stopped"
        roster.sessions[0].model = "sonnet"
        let usage = AgentUsage(inputTokens: 12)

        _ = roster.handle(.listed([info(first, "Renamed on the Mac", state: .working, model: "opus", usage: usage)], typedNames: [:]))

        #expect(roster.sessions[0].title == "Renamed on the Mac")
        #expect(roster.sessions[0].infoState == .working)
        #expect(roster.sessions[0].model == "opus")
        #expect(roster.sessions[0].usage == usage)
        #expect(roster.sessions[0].failure == nil)
    }

    @Test("a name typed on this phone is shown over the Mac's title, for the chat it was typed for only")
    func aTypedNameCoversTheMacsTitle() {
        var roster = AgentRoster()
        _ = roster.handle(.listed([info(first, "Claude Code"), info(second, "Codex")], typedNames: [second: "Release notes"]))

        #expect(roster.sessions.map(\.title) == ["Claude Code", "Release notes"])
    }

    @Test("a listing forgets the waiting messages and every ask for a conversation, since the Mac may have restarted")
    func aListingForgetsQueuesAndAsks() {
        var roster = roster(first)
        roster.queues[first] = ["and then deploy"]
        _ = roster.historyRequests.claim(first, isLoaded: false, wireIsUp: true)

        _ = roster.handle(.listed([info(first)], typedNames: [:]))

        #expect(roster.queues.isEmpty)
        #expect(roster.historyRequests == AgentHistoryRequests())
    }

    @Test("a listing leaves the chat held for the panel to take, even one the Mac no longer lists")
    func aListingLeavesTheNewChatMark() {
        var roster = roster(first)
        _ = roster.handle(.created(info(second), typedName: nil))
        _ = roster.handle(.listed([info(first)], typedNames: [:]))

        #expect(roster.newID == second)
    }

    @Test("a new chat joins the list, comes to the front, is left for the panel and is asked for from its start")
    func aNewChatComesToTheFront() {
        var roster = roster(first)
        let effects = roster.handle(.created(info(second, "Write tests", state: .working), typedName: nil))

        #expect(roster.sessions.map(\.id) == [first, second])
        #expect(roster.sessions[1].title == "Write tests")
        #expect(roster.sessions[1].state == .working)
        #expect(roster.selectedID == second)
        #expect(roster.newID == second)
        #expect(effects == [.loadHistory(chatID: second, since: 0)])
    }

    @Test("a new chat that already has a name typed here is listed under it")
    func aNewChatTakesItsTypedName() {
        var roster = AgentRoster()
        _ = roster.handle(.created(info(first, "Claude Code"), typedName: "Release notes"))

        #expect(roster.sessions[0].title == "Release notes")
    }

    @Test("a chat announced as new that is already held keeps everything but its state, and is still asked for from its start")
    func aKnownChatAnnouncedAsNewKeepsItsConversation() {
        var roster = roster(first, second)
        roster.sessions[0].receive(replay: [event(1, .userPrompt(text: "hello"))], truncatedAtFront: false)
        roster.sessions[0].model = "sonnet"
        let read = roster.sessions[0].transcript

        let effects = roster.handle(.created(info(first, "Another title", state: .working, model: "opus"), typedName: "Typed"))

        #expect(roster.sessions.map(\.id) == [first, second])
        #expect(roster.sessions[0].infoState == .working)
        #expect(roster.sessions[0].title == "Claude Code")
        #expect(roster.sessions[0].model == "sonnet")
        #expect(roster.sessions[0].transcript == read)
        #expect(roster.sessions[0].isLoaded)
        #expect(roster.selectedID == first)
        #expect(roster.newID == first)
        #expect(effects == [.loadHistory(chatID: first, since: 0)])
    }

    @Test("closing the chat in front moves to the first one left, and hands what else is held under its id to be forgotten")
    func closingTheFrontChatMovesToTheFirstLeft() {
        var roster = roster(first, second)
        let effects = roster.handle(.closed(id: first))

        #expect(roster.sessions.map(\.id) == [second])
        #expect(roster.selectedID == second)
        #expect(effects == [.forgetChat(chatID: first)])
    }

    @Test("closing a chat that is not in front leaves the one that is")
    func closingAnotherChatLeavesTheSelection() {
        let third = UUID()
        var roster = roster(first, second, third)
        roster.selectedID = second
        _ = roster.handle(.closed(id: third))

        #expect(roster.sessions.map(\.id) == [first, second])
        #expect(roster.selectedID == second)
    }

    @Test("closing the last chat leaves none in front")
    func closingTheLastChatLeavesNoSelection() {
        var roster = roster(first)
        _ = roster.handle(.closed(id: first))

        #expect(roster.sessions.isEmpty)
        #expect(roster.selectedID == nil)
    }

    @Test("a close for a chat the phone does not hold changes the list in nothing, and is still handed on to be forgotten")
    func closingAnUnknownChatIsStillForgotten() {
        let unknown = UUID()
        var roster = roster(first)
        let effects = roster.handle(.closed(id: unknown))

        #expect(roster.sessions.map(\.id) == [first])
        #expect(roster.selectedID == first)
        #expect(effects == [.forgetChat(chatID: unknown)])
    }

    @Test("a new chat closed before the panel took it is not left to be opened")
    func closingANewChatTakesItsMark() {
        var roster = roster(first)
        _ = roster.handle(.created(info(second), typedName: nil))
        _ = roster.handle(.closed(id: second))

        #expect(roster.newID == nil)
        #expect(roster.selectedID == first)

        _ = roster.handle(.created(info(second), typedName: nil))
        _ = roster.handle(.closed(id: first))
        #expect(roster.newID == second)
    }
}
