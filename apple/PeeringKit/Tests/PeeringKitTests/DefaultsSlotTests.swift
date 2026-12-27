import Foundation
import Testing

@testable import PeeringKit

@Suite("A value kept under one defaults key")
struct DefaultsSlotTests {
    private let temporary = TemporaryDefaults()
    private let key = "Peering.probe"
    private let sideKey = "Peering.probe.unreadable"

    private struct Note: Codable, Equatable {
        var words: [String]
        /// Added after the first shape shipped, so bytes without it must still load.
        var pinned: Bool

        init(words: [String], pinned: Bool = false) {
            self.words = words
            self.pinned = pinned
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            words = try values.decode([String].self, forKey: .words)
            pinned = try values.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        }
    }

    /// JSON has no not-a-number, so encoding this throws.
    private struct Measure: Codable, Equatable {
        var amount: Double
    }

    private let halfWritten = Data(#"{"words":["one","tw"#.utf8)
    private let newerShape = Data(#"{"words":{"first":"one"}}"#.utf8)

    @Test func nothingStoredLoadsAsNothing() {
        let slot = DefaultsSlot<Note>(key: key, defaults: temporary.make())
        #expect(slot.load() == .nothing)
        #expect(slot.load().value == nil)
    }

    @Test func aSavedValueLoadsBack() throws {
        let slot = DefaultsSlot<Note>(key: key, defaults: temporary.make())
        try slot.save(Note(words: ["one"], pinned: true))
        #expect(slot.load() == .value(Note(words: ["one"], pinned: true)))
    }

    @Test func whatIsWrittenIsThePlainJSONAnOlderBuildReads() throws {
        let defaults = temporary.make()
        try DefaultsSlot<[String]>(key: key, defaults: defaults).save(["one", "two"])
        let stored = try #require(defaults.data(forKey: key))
        #expect(try JSONDecoder().decode([String].self, from: stored) == ["one", "two"])
    }

    @Test func aValueFromAnOlderShapeStillLoads() {
        let defaults = temporary.make()
        defaults.set(Data(#"{"words":["one"]}"#.utf8), forKey: key)
        #expect(DefaultsSlot<Note>(key: key, defaults: defaults).load() == .value(Note(words: ["one"])))
    }

    @Test func halfWrittenBytesLoadAsUnreadableWithTheirKeySizeAndReason() {
        let defaults = temporary.make()
        defaults.set(halfWritten, forKey: key)
        let expected = UnreadableStoredValue(key: key, byteCount: halfWritten.count, reason: .dataCorrupted)
        #expect(DefaultsSlot<Note>(key: key, defaults: defaults).load() == .unreadable(expected))
    }

    @Test func bytesOfAnotherShapeLoadAsUnreadable() {
        let defaults = temporary.make()
        defaults.set(newerShape, forKey: key)
        let expected = UnreadableStoredValue(key: key, byteCount: newerShape.count, reason: .typeMismatch)
        #expect(DefaultsSlot<Note>(key: key, defaults: defaults).load() == .unreadable(expected))
    }

    @Test func aValueThatIsNotBytesIsUnreadable() {
        let defaults = temporary.make()
        defaults.set("one", forKey: key)
        let expected = UnreadableStoredValue(key: key, byteCount: 0, reason: .notData)
        #expect(DefaultsSlot<Note>(key: key, defaults: defaults).load() == .unreadable(expected))
    }

    @Test func loadingUnreadableBytesWritesNothing() {
        let defaults = temporary.make()
        defaults.set(halfWritten, forKey: key)
        _ = DefaultsSlot<Note>(key: key, defaults: defaults).load()
        #expect(defaults.data(forKey: key) == halfWritten)
        #expect(defaults.object(forKey: sideKey) == nil)
    }

    @Test func aSaveOverUnreadableBytesKeepsThemUnderTheSideKey() throws {
        let defaults = temporary.make()
        defaults.set(halfWritten, forKey: key)
        let slot = DefaultsSlot<Note>(key: key, defaults: defaults)
        try slot.save(Note(words: ["new"]))
        #expect(defaults.data(forKey: sideKey) == halfWritten)
        #expect(slot.load() == .value(Note(words: ["new"])))
    }

    @Test func anUpdateOverUnreadableBytesStartsFromTheFallbackAndKeepsThem() throws {
        let defaults = temporary.make()
        defaults.set(newerShape, forKey: key)
        let slot = DefaultsSlot<Note>(key: key, defaults: defaults)
        try slot.update(from: Note(words: [])) { $0.words.append("new") }
        #expect(defaults.data(forKey: sideKey) == newerShape)
        #expect(slot.load() == .value(Note(words: ["new"])))
    }

    @Test func anUpdateChangesWhatIsStoredAndNotTheFallback() throws {
        let slot = DefaultsSlot<Note>(key: key, defaults: temporary.make())
        try slot.save(Note(words: ["one"]))
        let updated = try slot.update(from: Note(words: ["fallback"])) { $0.words.append("two") }
        #expect(updated == Note(words: ["one", "two"]))
        #expect(slot.load() == .value(updated))
    }

    @Test func aStoredStringIsKeptAsItWasUnderTheSideKey() throws {
        let defaults = temporary.make()
        defaults.set("one", forKey: key)
        try DefaultsSlot<Note>(key: key, defaults: defaults).save(Note(words: ["new"]))
        #expect(defaults.string(forKey: sideKey) == "one")
    }

    @Test func theNewestUnreadableBytesReplaceTheOlderSideCopy() throws {
        let defaults = temporary.make()
        let slot = DefaultsSlot<Note>(key: key, defaults: defaults)
        defaults.set(halfWritten, forKey: key)
        try slot.save(Note(words: ["first"]))
        defaults.set(newerShape, forKey: key)
        try slot.save(Note(words: ["second"]))
        #expect(defaults.data(forKey: sideKey) == newerShape)
        #expect(slot.load() == .value(Note(words: ["second"])))
    }

    @Test func savesOverReadableBytesLeaveTheSideCopyAlone() throws {
        let defaults = temporary.make()
        let slot = DefaultsSlot<Note>(key: key, defaults: defaults)
        try slot.save(Note(words: ["first"]))
        #expect(defaults.object(forKey: sideKey) == nil)

        defaults.set(halfWritten, forKey: key)
        try slot.save(Note(words: ["second"]))
        try slot.save(Note(words: ["third"]))
        try slot.update(from: Note(words: [])) { $0.words.append("fourth") }
        #expect(defaults.data(forKey: sideKey) == halfWritten)
    }

    @Test func anEncodeFailureIsThrownAndLeavesTheStoredValue() throws {
        let slot = DefaultsSlot<Measure>(key: key, defaults: temporary.make())
        try slot.save(Measure(amount: 1))
        #expect(throws: EncodingError.self) { try slot.save(Measure(amount: .nan)) }
        #expect(throws: EncodingError.self) { try slot.update(from: Measure(amount: 0)) { $0.amount = .nan } }
        #expect(slot.load() == .value(Measure(amount: 1)))
    }

    @Test func anEncodeFailureOverUnreadableBytesLeavesThemWhereTheyWere() {
        let defaults = temporary.make()
        defaults.set(halfWritten, forKey: key)
        let slot = DefaultsSlot<Measure>(key: key, defaults: defaults)
        #expect(throws: EncodingError.self) { try slot.save(Measure(amount: .nan)) }
        #expect(defaults.data(forKey: key) == halfWritten)
        #expect(defaults.object(forKey: sideKey) == nil)
    }

    @Test func aStoreThatCannotReportAFailedSaveStillLeavesTheStoredValue() throws {
        let slot = DefaultsSlot<Measure>(key: key, defaults: temporary.make())
        try slot.save(Measure(amount: 1))
        slot.saveOrLog(Measure(amount: .nan))
        slot.updateOrLog(from: Measure(amount: 0)) { $0.amount = .nan }
        #expect(slot.load() == .value(Measure(amount: 1)))
    }

    @Test func aStoreThatCannotReportAFailedSaveStillSavesAndKeepsUnreadableBytes() {
        let defaults = temporary.make()
        defaults.set(halfWritten, forKey: key)
        let slot = DefaultsSlot<Note>(key: key, defaults: defaults)
        slot.updateOrLog(from: Note(words: [])) { $0.words.append("new") }
        #expect(defaults.data(forKey: sideKey) == halfWritten)
        slot.saveOrLog(Note(words: ["newer"]))
        #expect(slot.load() == .value(Note(words: ["newer"])))
        #expect(defaults.data(forKey: sideKey) == halfWritten)
    }
}
