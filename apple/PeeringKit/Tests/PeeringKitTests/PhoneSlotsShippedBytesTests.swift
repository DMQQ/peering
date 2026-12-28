import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

/// Each store is written here the way the shipped build wrote it, under the key it used, and read back the way that build reads.
@Suite("A phone store reads what the shipped build wrote and writes what that build reads")
struct PhoneSlotsShippedBytesTests {
    private let temporary = TemporaryDefaults()
    private let moment = Date(timeIntervalSinceReferenceDate: 700_000_000)

    /// The app's `Macro`, field for field: the type is the app's and this package cannot name it.
    private struct ShippedMacro: Codable, Equatable {
        let id: String
        let title: String
        let keyCode: UInt16
        let modifiers: Modifiers
    }

    private func decoded<Value: Decodable>(_: Value.Type, under key: String, in defaults: UserDefaults) throws -> Value {
        try JSONDecoder().decode(Value.self, from: try #require(defaults.data(forKey: key)))
    }

    @Test func customMacros() throws {
        let key = "Peering.customMacros"
        let defaults = temporary.make()
        defaults.set(Data(#"[{"id":"custom-7C2E","title":"⇧⌘K","keyCode":40,"modifiers":1179648}]"#.utf8), forKey: key)
        let slot = PhoneSlots.customMacros(of: ShippedMacro.self, in: defaults)
        let shipped = ShippedMacro(id: "custom-7C2E", title: "⇧⌘K", keyCode: 40, modifiers: [.shift, .command])

        #expect(slot.load() == .value([shipped]))

        let added = ShippedMacro(id: "custom-91AF", title: "⌃C", keyCode: 8, modifiers: .control)
        try slot.save([shipped, added])
        #expect(try decoded([ShippedMacro].self, under: key, in: defaults) == [shipped, added])
    }

    @Test func hostMACAddresses() throws {
        let key = "hostMACAddresses"
        let defaults = temporary.make()
        let shipped = ["mac-a": ["a4:83:e7:00:11:22", "a4:83:e7:00:11:23"], "mac-b": []]
        defaults.set(try JSONEncoder().encode(shipped), forKey: key)
        let slot = PhoneSlots.hostMACAddresses(in: defaults)

        #expect(slot.load() == .value(shipped))

        try slot.save(["mac-c": ["f0:18:98:aa:bb:cc"]])
        #expect(try decoded([String: [String]].self, under: key, in: defaults) == ["mac-c": ["f0:18:98:aa:bb:cc"]])
    }

    @Test func hostLastConnectedAt() throws {
        let key = "hostLastConnectedAt"
        let defaults = temporary.make()
        defaults.set(Data(#"{"mac-a":700000000,"mac-b":700000060.5}"#.utf8), forKey: key)
        let slot = PhoneSlots.hostLastConnectedAt(in: defaults)

        #expect(slot.load() == .value(["mac-a": moment, "mac-b": moment + 60.5]))

        try slot.save(["mac-a": moment + 120])
        #expect(try decoded([String: Date].self, under: key, in: defaults) == ["mac-a": moment + 120])
        #expect(try decoded([String: Double].self, under: key, in: defaults) == ["mac-a": 700_000_120])
    }

    @Test func relayRemainingReport() throws {
        let key = "Peering.relayRemainingReport"
        let defaults = temporary.make()
        let shipped = RelayRemainingReport(seconds: 1800, receivedAt: moment)
        defaults.set(try JSONEncoder().encode(shipped), forKey: key)
        let slot = PhoneSlots.relayRemainingReport(in: defaults)

        #expect(slot.load() == .value(shipped))

        let later = RelayRemainingReport(seconds: 600, receivedAt: moment + 1200)
        try slot.save(later)
        #expect(try decoded(RelayRemainingReport.self, under: key, in: defaults) == later)

        slot.remove()
        #expect(defaults.object(forKey: key) == nil)
    }

    @Test func pendingPushForgets() throws {
        let key = "Peering.pendingPushForgets"
        let defaults = temporary.make()
        defaults.set(try JSONEncoder().encode(Set(["mac-a", "mac-b"])), forKey: key)

        var debt = PushForgetDebt.load(from: defaults)
        #expect(debt.hostIDs == ["mac-a", "mac-b"])

        debt.clear("mac-a")
        debt.owe("mac-c")
        debt.save(to: defaults)
        #expect(try decoded(Set<String>.self, under: key, in: defaults) == ["mac-b", "mac-c"])
        #expect(PushForgetDebt.load(from: defaults) == debt)
    }

    @Test func customHostNames() throws {
        let key = "Peering.customHostNames"
        let defaults = temporary.make()
        defaults.set(["mac-a": "Studio"], forKey: key)
        let slot = PhoneSlots.customHostNames(in: defaults)

        #expect(slot.load() == .value(["mac-a": "Studio"]))

        try slot.save(["mac-a": "Studio", "mac-b": "Laptop"])
        #expect(defaults.dictionary(forKey: key) as? [String: String] == ["mac-a": "Studio", "mac-b": "Laptop"])
    }

    @Test func agentTabOrder() throws {
        let key = "agentTabOrder"
        let defaults = temporary.make()
        let first = UUID().uuidString, second = UUID().uuidString
        defaults.set([first, second], forKey: key)
        let slot = PhoneSlots.agentTabOrder(in: defaults)

        #expect(slot.load() == .value([first, second]))

        try slot.save([second, first])
        #expect(defaults.stringArray(forKey: key) == [second, first])
    }

    @Test(arguments: [nil, "mac-a"] as [String?])
    func agentChatNames(hostKey: String?) {
        let key = hostKey.map { "Peering.agentChatNames.\($0)" } ?? "Peering.agentChatNames"
        let defaults = temporary.make()
        let named = UUID(), renamed = UUID()
        defaults.set([named.uuidString: "Release notes"], forKey: key)
        let names = AgentChatNames(defaults: defaults, hostKey: hostKey)

        #expect(names.name(for: named) == "Release notes")

        names.setName("Site copy", for: renamed)
        #expect(defaults.dictionary(forKey: key) as? [String: String] == [named.uuidString: "Release notes", renamed.uuidString: "Site copy"])
    }
}
