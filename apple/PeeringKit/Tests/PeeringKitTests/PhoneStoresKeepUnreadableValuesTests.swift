import Foundation
import Testing

@testable import PeeringKit

/// Both stores used to read a value they could not decode as "nothing stored" and write their next change over it.
@Suite("Chat names and the push forget debt show nothing for a value they could not read, leave it, and keep it aside on their next save")
struct PhoneStoresKeepUnreadableValuesTests {
    private let temporary = TemporaryDefaults()

    @Test func aChatNamedOverNamesThatCannotBeRead() {
        let key = "Peering.agentChatNames.mac-a"
        let defaults = temporary.make()
        // A later build's shape: each name with the moment it was typed.
        let later = [UUID().uuidString: ["name": "Release notes", "typedAt": "2026-12-01"]]
        defaults.set(later, forKey: key)
        let names = AgentChatNames(defaults: defaults, hostKey: "mac-a")
        let chat = UUID()

        #expect(names.name(for: chat) == nil)
        names.forget(chat)
        names.setName("  ", for: chat)
        names.keep(only: [])
        #expect(defaults.dictionary(forKey: key) as? [String: [String: String]] == later)
        #expect(defaults.object(forKey: key + ".unreadable") == nil)

        names.setName("Site copy", for: chat)

        #expect(defaults.dictionary(forKey: key + ".unreadable") as? [String: [String: String]] == later)
        #expect(names.name(for: chat) == "Site copy")
    }

    @Test func forgettingAChatThatHasNoNameWritesNothing() {
        let defaults = temporary.make()
        let names = AgentChatNames(defaults: defaults, hostKey: "mac-a")

        names.forget(UUID())
        names.setName("", for: UUID())

        #expect(defaults.object(forKey: "Peering.agentChatNames.mac-a") == nil)
    }

    @Test func aForgetOwedOverADebtThatCannotBeRead() {
        let key = "Peering.pendingPushForgets"
        let defaults = temporary.make()
        let bytes = Data(#"{"mac-a":{"owedSince":700000000}}"#.utf8)
        defaults.set(bytes, forKey: key)

        var debt = PushForgetDebt.load(from: defaults)
        #expect(debt.hostIDs.isEmpty)
        #expect(defaults.data(forKey: key) == bytes)
        #expect(defaults.object(forKey: key + ".unreadable") == nil)

        debt.owe("mac-b")
        debt.save(to: defaults)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(PushForgetDebt.load(from: defaults).hostIDs == ["mac-b"])
    }
}
