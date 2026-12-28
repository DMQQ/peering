import Foundation
import Testing

@testable import PeeringKit

@Suite("The typed names a listing is shown under")
struct AgentChatNamesListingTests {
    private let temporary = TemporaryDefaults()

    @Test("only the chats asked about that have a name typed here are named")
    func onlyTypedNamesOfTheChatsAskedAbout() {
        let names = AgentChatNames(defaults: temporary.make(), hostKey: "mac")
        let (named, plain, elsewhere) = (UUID(), UUID(), UUID())
        names.setName("Release notes", for: named)
        names.setName("Not listed", for: elsewhere)

        #expect(names.names(of: [named, plain]) == [named: "Release notes"])
    }

    @Test("a chat listed twice is named once")
    func aChatListedTwiceIsNamedOnce() {
        let names = AgentChatNames(defaults: temporary.make(), hostKey: "mac")
        let chat = UUID()
        names.setName("Release notes", for: chat)

        #expect(names.names(of: [chat, chat]) == [chat: "Release notes"])
    }
}
