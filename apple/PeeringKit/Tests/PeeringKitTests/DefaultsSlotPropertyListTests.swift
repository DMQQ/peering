import Foundation
import Testing

@testable import PeeringKit

@Suite("A value kept as a property list under a defaults key")
struct DefaultsSlotPropertyListTests {
    private let temporary = TemporaryDefaults()
    private let key = "Peering.probe"
    private let sideKey = "Peering.probe.unreadable"

    private struct Note: Codable, Equatable {
        var words: [String]
        var count: Int
    }

    private func slot<Value: Codable>(of _: Value.Type, in defaults: UserDefaults) -> DefaultsSlot<Value> {
        DefaultsSlot(key: key, defaults: defaults, storedAs: .propertyList)
    }

    private func isUnreadable<Value: Codable>(_ loaded: DefaultsSlot<Value>.Loaded, as reason: UnreadableStoredValue.Reason) -> Bool {
        guard case .unreadable(let unreadable) = loaded else { return false }
        return unreadable.key == key && unreadable.reason == reason && unreadable.byteCount > 0
    }

    @Test func aDictionaryAnOlderBuildSetItselfLoads() {
        let defaults = temporary.make()
        defaults.set(["mac-a": "Studio", "mac-b": "Laptop"], forKey: key)
        #expect(slot(of: [String: String].self, in: defaults).load() == .value(["mac-a": "Studio", "mac-b": "Laptop"]))
    }

    @Test func aSavedDictionaryIsTheOneAnOlderBuildReadsAndNotBytes() throws {
        let defaults = temporary.make()
        try slot(of: [String: String].self, in: defaults).save(["mac-a": "Studio"])

        #expect(defaults.dictionary(forKey: key) as? [String: String] == ["mac-a": "Studio"])
        #expect(defaults.data(forKey: key) == nil)
    }

    @Test func anArrayOfStringsGoesBothWays() throws {
        let defaults = temporary.make()
        defaults.set(["one", "two"], forKey: key)
        let slot = slot(of: [String].self, in: defaults)
        #expect(slot.load() == .value(["one", "two"]))

        try slot.save(["two", "one", "three"])
        #expect(defaults.stringArray(forKey: key) == ["two", "one", "three"])
    }

    @Test func aStructIsKeptAsADictionaryOfItsFields() throws {
        let defaults = temporary.make()
        let slot = slot(of: Note.self, in: defaults)
        try slot.save(Note(words: ["one"], count: 3))

        let stored = try #require(defaults.dictionary(forKey: key))
        #expect(stored["words"] as? [String] == ["one"])
        #expect(stored["count"] as? Int == 3)
        #expect(slot.load() == .value(Note(words: ["one"], count: 3)))
    }

    @Test func nothingStoredIsNothingAndAnEmptyDictionaryIsAValue() throws {
        let defaults = temporary.make()
        let slot = slot(of: [String: String].self, in: defaults)
        #expect(slot.load() == .nothing)

        try slot.save([:])
        #expect(slot.load() == .value([:]))
    }

    @Test func aDictionaryHoldingAnotherTypeIsUnreadableAndIsNotTouchedByLoading() {
        let defaults = temporary.make()
        defaults.set(["mac-a": 7], forKey: key)

        #expect(isUnreadable(slot(of: [String: String].self, in: defaults).load(), as: .typeMismatch))
        #expect(defaults.dictionary(forKey: key) as? [String: Int] == ["mac-a": 7])
        #expect(defaults.object(forKey: sideKey) == nil)
    }

    @Test func bytesUnderAKeyKeptAsAPropertyListAreUnreadable() {
        let defaults = temporary.make()
        defaults.set(Data(#"{"mac-a":"Studio"}"#.utf8), forKey: key)
        #expect(isUnreadable(slot(of: [String: String].self, in: defaults).load(), as: .typeMismatch))
    }

    @Test func aSaveOverAnUnreadablePropertyListKeepsItUnderTheSideKey() throws {
        let defaults = temporary.make()
        defaults.set(["mac-a": 7], forKey: key)
        let slot = slot(of: [String: String].self, in: defaults)

        try slot.update(from: [:]) { $0["mac-b"] = "Laptop" }

        #expect(defaults.dictionary(forKey: sideKey) as? [String: Int] == ["mac-a": 7])
        #expect(slot.load() == .value(["mac-b": "Laptop"]))
    }

    @Test func removingAnUnreadablePropertyListKeepsItUnderTheSideKey() {
        let defaults = temporary.make()
        defaults.set(["one", "two"], forKey: key)
        let slot = slot(of: [String: String].self, in: defaults)

        slot.remove()

        #expect(slot.load() == .nothing)
        #expect(defaults.stringArray(forKey: sideKey) == ["one", "two"])
    }

    /// A property list is a dictionary or an array at the top, so a bare string has no form here.
    @Test func aValueWithNoPropertyListFormIsRefusedAndLeavesBothKeys() {
        let defaults = temporary.make()
        defaults.set(["mac-a": 7], forKey: key)
        let slot = slot(of: String.self, in: defaults)

        #expect(throws: EncodingError.self) { try slot.save("Studio") }
        slot.saveOrLog("Studio")

        #expect(defaults.dictionary(forKey: key) as? [String: Int] == ["mac-a": 7])
        #expect(defaults.object(forKey: sideKey) == nil)
    }
}
