import Foundation
import Testing

@testable import PeeringKit

@Suite("Agent chat names")
struct AgentChatNamesTests {
    private let temporary = TemporaryDefaults()

    private func defaults() -> UserDefaults {
        temporary.make()
    }

    @Test("a name typed here wins over the Mac's title")
    func typedNameWins() {
        let names = AgentChatNames(defaults: defaults(), hostKey: "mac")
        let chat = UUID()
        names.setName("Release notes", for: chat)

        #expect(names.title(for: chat, macTitle: "Claude Code") == "Release notes")
    }

    @Test("a chat nobody named keeps the Mac's title")
    func unnamedChatKeepsMacTitle() {
        let names = AgentChatNames(defaults: defaults(), hostKey: "mac")

        #expect(names.title(for: UUID(), macTitle: "Claude Code") == "Claude Code")
    }

    @Test("a name survives a new store over the same defaults, which is what a new listing reads")
    func nameSurvivesRelaunch() {
        let defaults = defaults()
        let chat = UUID()
        AgentChatNames(defaults: defaults, hostKey: "mac").setName("Release notes", for: chat)

        #expect(AgentChatNames(defaults: defaults, hostKey: "mac").title(for: chat, macTitle: "Claude Code") == "Release notes")
    }

    @Test("an empty name takes the typed one away")
    func emptyNameClears() {
        let names = AgentChatNames(defaults: defaults(), hostKey: "mac")
        let chat = UUID()
        names.setName("Release notes", for: chat)
        names.setName("  \n", for: chat)

        #expect(names.name(for: chat) == nil)
        #expect(names.title(for: chat, macTitle: "Claude Code") == "Claude Code")
    }

    @Test("a name is stored without the spaces around it")
    func nameIsTrimmed() {
        let names = AgentChatNames(defaults: defaults(), hostKey: "mac")
        let chat = UUID()
        names.setName("  Release notes ", for: chat)

        #expect(names.name(for: chat) == "Release notes")
    }

    @Test("closing a chat drops its name and leaves the others")
    func forgettingDropsOneName() {
        let names = AgentChatNames(defaults: defaults(), hostKey: "mac")
        let closed = UUID(), open = UUID()
        names.setName("Closed", for: closed)
        names.setName("Open", for: open)
        names.forget(closed)

        #expect(names.name(for: closed) == nil)
        #expect(names.name(for: open) == "Open")
    }

    @Test("names of chats the Mac no longer lists are dropped")
    func pruning() {
        let names = AgentChatNames(defaults: defaults(), hostKey: "mac")
        let kept = UUID(), gone = UUID()
        names.setName("Kept", for: kept)
        names.setName("Gone", for: gone)
        names.keep(only: [kept])

        #expect(names.name(for: kept) == "Kept")
        #expect(names.name(for: gone) == nil)
    }

    @Test("one Mac's listing does not prune another Mac's names")
    func namesAreKeptPerMac() {
        let defaults = defaults()
        let chat = UUID()
        AgentChatNames(defaults: defaults, hostKey: "studio").setName("Studio chat", for: chat)
        AgentChatNames(defaults: defaults, hostKey: "laptop").keep(only: [])

        #expect(AgentChatNames(defaults: defaults, hostKey: "studio").name(for: chat) == "Studio chat")
    }
}
