import Foundation
import Testing

@testable import PeeringKit

struct HostSessionHistoryTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)
    private static let unreadable = Data("not what this build wrote".utf8)

    private static func record(_ name: String) -> HostSessionHistory.Record {
        HostSessionHistory.Record(deviceName: name, started: start, ended: start + 60, bytes: 10)
    }

    private static func open(_ name: String, startedAfter seconds: TimeInterval = 0, bytes: Int = 0) -> HostSessionHistory.Open {
        HostSessionHistory.Open(
            deviceName: name, started: start + seconds, bytesAtStart: 100, lastSeen: start + seconds + 30, bytes: bytes
        )
    }

    private static func stored<Value: Encodable>(_ value: Value) throws -> Data {
        try JSONEncoder().encode(value)
    }

    // MARK: - Loading

    @Test func nothingStoredStartsEmptyAndIsSavedNormally() {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: nil)
        #expect(history.records.isEmpty)
        #expect(history.open.isEmpty)
        let writes = history.begin(id: "phone", deviceName: "Phone", at: Self.start, bytesSent: 0)
        #expect(writes.open?.keys.sorted() == ["phone"])
    }

    @Test func theStoredListIsReadInTheShapeEarlierBuildsWrote() throws {
        let json = """
        [{"id":"8E2B6D5C-1F0A-4C3B-9D7E-000000000001","deviceName":"Phone","started":1000,"ended":1060,"bytes":5}]
        """
        let history = HostSessionHistory(storedRecords: Data(json.utf8), storedOpen: nil)
        let record = try #require(history.records.first)
        #expect(record.deviceName == "Phone")
        #expect(record.started == Self.start)
        #expect(record.ended == Self.start + 60)
        #expect(record.bytes == 5)
    }

    @Test func theStoredOpenSessionsAreReadInTheShapeEarlierBuildsWrote() throws {
        let json = """
        {"phone":{"deviceName":"Phone","started":1000,"bytesAtStart":7,"lastSeen":1030,"bytes":3}}
        """
        let history = HostSessionHistory(storedRecords: nil, storedOpen: Data(json.utf8))
        #expect(history.open["phone"] == HostSessionHistory.Open(
            deviceName: "Phone", started: Self.start, bytesAtStart: 7, lastSeen: Self.start + 30, bytes: 3
        ))
    }

    @Test func aStoredListLongerThanTheLimitKeepsItsNewestRecords() throws {
        let stored = (0..<(HostSessionHistory.maximumRecords + 5)).map { Self.record("Phone \($0)") }
        let history = HostSessionHistory(storedRecords: try Self.stored(stored), storedOpen: nil)
        #expect(history.records == Array(stored.prefix(HostSessionHistory.maximumRecords)))
    }

    // MARK: - A stored value this build cannot read

    @Test func anUnreadableListIsNeverSavedOver() throws {
        var history = HostSessionHistory(storedRecords: Self.unreadable, storedOpen: nil)
        #expect(history.records.isEmpty)
        _ = history.begin(id: "phone", deviceName: "Phone", at: Self.start, bytesSent: 0)
        let ended = history.end(id: "phone", at: Self.start + 60, bytesSent: 50)
        let writes = try #require(ended)
        #expect(history.records.count == 1)
        #expect(writes.records == nil)
        #expect(writes.open == [:])
    }

    @Test func unreadableOpenSessionsAreNeverSavedOverAndNothingIsAdoptedFromThem() throws {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: Self.unreadable)
        let adoption = history.adoptAbandoned()
        #expect(adoption.adopted.isEmpty)
        #expect(adoption.writes.isEmpty)
        #expect(history.begin(id: "phone", deviceName: "Phone", at: Self.start, bytesSent: 0).isEmpty)
        #expect(history.touch(at: Self.start + 60, bytesSent: 10).isEmpty)
        let ended = history.end(id: "phone", at: Self.start + 90, bytesSent: 50)
        let writes = try #require(ended)
        #expect(writes.open == nil)
        #expect(writes.records?.count == 1)
    }

    // MARK: - Sessions the last run left open

    @Test func sessionsLeftOpenBecomeRecordsEndingWhenTheyWereLastSeen() throws {
        let left = ["a": Self.open("Phone", bytes: 40)]
        var history = HostSessionHistory(storedRecords: nil, storedOpen: try Self.stored(left))
        let adoption = history.adoptAbandoned()
        #expect(adoption.adopted == [Self.open("Phone", bytes: 40)])
        let record = try #require(history.records.first)
        #expect(record.deviceName == "Phone")
        #expect(record.started == Self.start)
        #expect(record.ended == Self.start + 30)
        #expect(record.bytes == 40)
        #expect(history.open.isEmpty)
        #expect(adoption.writes.open == [:])
        #expect(adoption.writes.records == history.records)
    }

    @Test func adoptedSessionsGoAboveTheStoredOnesNewestFirst() throws {
        let left = ["a": Self.open("Early", startedAfter: 0), "b": Self.open("Late", startedAfter: 500)]
        var history = HostSessionHistory(
            storedRecords: try Self.stored([Self.record("Stored")]), storedOpen: try Self.stored(left)
        )
        let adoption = history.adoptAbandoned()
        #expect(adoption.adopted.map(\.deviceName) == ["Early", "Late"])
        #expect(history.records.map(\.deviceName) == ["Late", "Early", "Stored"])
    }

    @Test func adoptingKeepsTheListWithinItsLimit() throws {
        let full = (0..<HostSessionHistory.maximumRecords).map { Self.record("Stored \($0)") }
        var history = HostSessionHistory(
            storedRecords: try Self.stored(full), storedOpen: try Self.stored(["a": Self.open("Left")])
        )
        _ = history.adoptAbandoned()
        #expect(history.records.count == HostSessionHistory.maximumRecords)
        #expect(history.records.first?.deviceName == "Left")
        #expect(history.records.last?.deviceName == "Stored \(HostSessionHistory.maximumRecords - 2)")
    }

    @Test func nothingLeftOpenAdoptsNothingAndWritesNothing() throws {
        var history = HostSessionHistory(storedRecords: try Self.stored([Self.record("Stored")]), storedOpen: nil)
        let adoption = history.adoptAbandoned()
        #expect(adoption.adopted.isEmpty)
        #expect(adoption.writes.isEmpty)
    }

    @Test func aSessionOfThisRunIsNotAdoptedByALaterStart() {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: nil)
        _ = history.adoptAbandoned()
        _ = history.begin(id: "phone", deviceName: "Phone", at: Self.start, bytesSent: 0)
        let second = history.adoptAbandoned()
        #expect(second.adopted.isEmpty)
        #expect(second.writes.isEmpty)
        #expect(history.open.keys.sorted() == ["phone"])
        #expect(history.records.isEmpty)
    }

    // MARK: - A session of this run

    @Test func aSessionThatBeginsIsOpenFromTheCounterAsItStood() {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: nil)
        let writes = history.begin(id: "phone", deviceName: "Phone", at: Self.start, bytesSent: 700)
        let expected = HostSessionHistory.Open(deviceName: "Phone", started: Self.start, bytesAtStart: 700, lastSeen: Self.start, bytes: 0)
        #expect(history.open == ["phone": expected])
        #expect(writes == HostSessionHistory.Writes(records: nil, open: ["phone": expected]))
    }

    @Test func aSessionBegunBeforeAnythingWasSentCountsFromZero() {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: nil)
        _ = history.begin(id: "phone", deviceName: "Phone", at: Self.start, bytesSent: nil)
        #expect(history.open["phone"]?.bytesAtStart == 0)
    }

    @Test func aTouchMovesEveryOpenSessionsEndAndBytesForward() {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: nil)
        _ = history.begin(id: "a", deviceName: "A", at: Self.start, bytesSent: 100)
        _ = history.begin(id: "b", deviceName: "B", at: Self.start + 10, bytesSent: 300)
        let writes = history.touch(at: Self.start + 60, bytesSent: 450)
        #expect(history.open["a"]?.lastSeen == Self.start + 60)
        #expect(history.open["a"]?.bytes == 350)
        #expect(history.open["b"]?.bytes == 150)
        #expect(writes == HostSessionHistory.Writes(records: nil, open: history.open))
    }

    @Test func aCounterThatStartedAgainNeverGivesNegativeBytes() {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: nil)
        _ = history.begin(id: "a", deviceName: "A", at: Self.start, bytesSent: 500)
        _ = history.touch(at: Self.start + 60, bytesSent: 20)
        #expect(history.open["a"]?.bytes == 0)
        _ = history.end(id: "a", at: Self.start + 90, bytesSent: 30)
        #expect(history.records.first?.bytes == 0)
    }

    @Test func aTouchWithNothingOpenWritesNothing() {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: nil)
        #expect(history.touch(at: Self.start, bytesSent: 10).isEmpty)
    }

    @Test func aSessionThatEndsGoesToTheTopOfTheListWithWhatItSent() throws {
        var history = HostSessionHistory(storedRecords: try Self.stored([Self.record("Stored")]), storedOpen: nil)
        _ = history.begin(id: "phone", deviceName: "Phone", at: Self.start, bytesSent: 100)
        let ended = history.end(id: "phone", at: Self.start + 90, bytesSent: 350)
        let writes = try #require(ended)
        #expect(history.records.map(\.deviceName) == ["Phone", "Stored"])
        #expect(history.records.first?.started == Self.start)
        #expect(history.records.first?.ended == Self.start + 90)
        #expect(history.records.first?.bytes == 250)
        #expect(history.open.isEmpty)
        #expect(writes == HostSessionHistory.Writes(records: history.records, open: [:]))
    }

    @Test func aSessionEndingWithNoCounterLeftSentNothingMore() {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: nil)
        _ = history.begin(id: "phone", deviceName: "Phone", at: Self.start, bytesSent: 100)
        _ = history.end(id: "phone", at: Self.start + 90, bytesSent: nil)
        #expect(history.records.first?.bytes == 0)
    }

    @Test func endingASessionThatIsNotOpenRecordsNothingAndWritesNothing() {
        var history = HostSessionHistory(storedRecords: nil, storedOpen: nil)
        #expect(history.end(id: "never seen", at: Self.start, bytesSent: 10) == nil)
        #expect(history.records.isEmpty)
    }

    @Test func theListDropsItsOldestRecordOnceItIsFull() throws {
        let full = (0..<HostSessionHistory.maximumRecords).map { Self.record("Stored \($0)") }
        var history = HostSessionHistory(storedRecords: try Self.stored(full), storedOpen: nil)
        _ = history.begin(id: "phone", deviceName: "Phone", at: Self.start, bytesSent: 0)
        _ = history.end(id: "phone", at: Self.start + 90, bytesSent: 0)
        #expect(history.records.count == HostSessionHistory.maximumRecords)
        #expect(history.records.first?.deviceName == "Phone")
        #expect(history.records.last?.deviceName == "Stored \(HostSessionHistory.maximumRecords - 2)")
    }
}
