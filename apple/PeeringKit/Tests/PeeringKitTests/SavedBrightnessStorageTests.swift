import Foundation
import Testing

@testable import PeeringKit

@Suite("The brightness privacy mode owes back survives a build that cannot read it")
struct SavedBrightnessStorageTests {
    private typealias Entry = SavedBrightnessStorage.Entry

    private let temporary = TemporaryDefaults()
    private let key = SavedBrightnessStorage.key

    @Test func whatWasSavedComesBackAndIsStoredAsTheOlderBuildsWroteIt() throws {
        let defaults = temporary.make()
        let storage = SavedBrightnessStorage(defaults: defaults)
        let owed = [Entry(displayID: 1, value: 0.75), Entry(displayID: 69_734_208, value: 0.5)]

        storage.save(owed)

        #expect(storage.load() == .value(owed))
        let stored = try #require(defaults.data(forKey: key))
        let fields = try #require(JSONSerialization.jsonObject(with: stored) as? [[String: NSNumber]])
        #expect(fields == [["displayID": 1, "value": 0.75], ["displayID": 69_734_208, "value": 0.5]])
    }

    @Test func aValueAnOlderBuildWroteIsRead() {
        let defaults = temporary.make()
        defaults.set(Data(#"[{"displayID":2,"value":0.25}]"#.utf8), forKey: key)

        #expect(SavedBrightnessStorage(defaults: defaults).load() == .value([Entry(displayID: 2, value: 0.25)]))
    }

    @Test func nothingOwedIsNothingStored() {
        let defaults = temporary.make()
        let storage = SavedBrightnessStorage(defaults: defaults)
        storage.save([Entry(displayID: 1, value: 0.75)])

        storage.save([])

        #expect(defaults.object(forKey: key) == nil)
        #expect(storage.load() == .nothing)
    }

    @Test func aValueThisBuildCannotReadIsReportedLeftAloneAndKeptAsideOnTheNextSave() {
        let defaults = temporary.make()
        let bytes = Data(#"{"version":2,"displays":[{"id":1,"brightness":0.75}]}"#.utf8)
        defaults.set(bytes, forKey: key)
        let storage = SavedBrightnessStorage(defaults: defaults)

        #expect(storage.load() == .unreadable(UnreadableStoredValue(key: key, byteCount: bytes.count, reason: .typeMismatch)))
        #expect(defaults.data(forKey: key) == bytes)
        #expect(defaults.object(forKey: key + ".unreadable") == nil)

        let owed = [Entry(displayID: 3, value: 1)]
        storage.save(owed)

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(storage.load() == .value(owed))
    }

    @Test func forgettingAValueThisBuildCannotReadKeepsItAsideFirst() {
        let defaults = temporary.make()
        let bytes = Data(#"[{"displayID":1,"val"#.utf8)
        defaults.set(bytes, forKey: key)

        SavedBrightnessStorage(defaults: defaults).save([])

        #expect(defaults.data(forKey: key + ".unreadable") == bytes)
        #expect(defaults.object(forKey: key) == nil)
    }
}
