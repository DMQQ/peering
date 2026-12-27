import Foundation
import Testing

@testable import PeeringKit

@Suite("A value kept as text under a defaults key, and a value forgotten")
struct DefaultsSlotTextAndRemovalTests {
    private let temporary = TemporaryDefaults()
    private let key = "Peering.probe"
    private let sideKey = "Peering.probe.unreadable"

    private struct Note: Codable, Equatable {
        var words: [String]
    }

    private let newerShape = #"{"words":{"first":"one"}}"#

    private func textSlot(in defaults: UserDefaults) -> DefaultsSlot<Note> {
        DefaultsSlot(key: key, defaults: defaults, storedAs: .jsonText)
    }

    @Test func aValueSavedAsTextIsTheJSONAViewReadsAsAString() throws {
        let defaults = temporary.make()
        try textSlot(in: defaults).save(Note(words: ["one"]))

        let stored = try #require(defaults.string(forKey: key))
        #expect(try JSONDecoder().decode(Note.self, from: Data(stored.utf8)) == Note(words: ["one"]))
        #expect(textSlot(in: defaults).load() == .value(Note(words: ["one"])))
    }

    @Test func textAnOlderBuildWroteLoads() {
        let defaults = temporary.make()
        defaults.set(#"{"words":["one","two"]}"#, forKey: key)
        #expect(textSlot(in: defaults).load() == .value(Note(words: ["one", "two"])))
    }

    @Test func emptyTextIsNothingStored() throws {
        let defaults = temporary.make()
        defaults.set("", forKey: key)
        let slot = textSlot(in: defaults)
        #expect(slot.load() == .nothing)

        try slot.save(Note(words: ["one"]))
        #expect(defaults.object(forKey: sideKey) == nil)
    }

    @Test func textOfAnotherShapeIsUnreadableWithItsSizeAndIsNotTouchedByLoading() {
        let defaults = temporary.make()
        defaults.set(newerShape, forKey: key)
        let expected = UnreadableStoredValue(key: key, byteCount: newerShape.utf8.count, reason: .typeMismatch)

        #expect(textSlot(in: defaults).load() == .unreadable(expected))
        #expect(defaults.string(forKey: key) == newerShape)
        #expect(defaults.object(forKey: sideKey) == nil)
    }

    @Test func bytesUnderAKeyKeptAsTextAreUnreadable() {
        let defaults = temporary.make()
        defaults.set(Data(#"{"words":["one"]}"#.utf8), forKey: key)
        let expected = UnreadableStoredValue(key: key, byteCount: 0, reason: .notText)
        #expect(textSlot(in: defaults).load() == .unreadable(expected))
    }

    @Test func aSaveOverUnreadableTextKeepsItUnderTheSideKey() throws {
        let defaults = temporary.make()
        defaults.set(newerShape, forKey: key)
        let slot = textSlot(in: defaults)

        try slot.save(Note(words: ["new"]))

        #expect(defaults.string(forKey: sideKey) == newerShape)
        #expect(slot.load() == .value(Note(words: ["new"])))
    }

    @Test func removingAReadableValueLeavesNothingAndNoSideCopy() throws {
        let defaults = temporary.make()
        let slot = DefaultsSlot<Note>(key: key, defaults: defaults)
        try slot.save(Note(words: ["one"]))

        slot.remove()

        #expect(slot.load() == .nothing)
        #expect(defaults.object(forKey: sideKey) == nil)
    }

    @Test func removingUnreadableBytesKeepsThemUnderTheSideKey() {
        let defaults = temporary.make()
        let bytes = Data(newerShape.utf8)
        defaults.set(bytes, forKey: key)
        let slot = DefaultsSlot<Note>(key: key, defaults: defaults)

        slot.remove()

        #expect(slot.load() == .nothing)
        #expect(defaults.data(forKey: sideKey) == bytes)
    }

    @Test func removingWhereNothingIsStoredLeavesAnEarlierSideCopyAlone() throws {
        let defaults = temporary.make()
        let bytes = Data(newerShape.utf8)
        defaults.set(bytes, forKey: key)
        let slot = DefaultsSlot<Note>(key: key, defaults: defaults)
        slot.remove()

        slot.remove()

        #expect(defaults.data(forKey: sideKey) == bytes)
    }
}
