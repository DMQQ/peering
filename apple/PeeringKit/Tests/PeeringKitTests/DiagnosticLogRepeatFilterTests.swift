import Foundation
import Testing
@testable import PeeringKit

struct DiagnosticLogRepeatFilterTests {
    private typealias Entry = DiagnosticLogRepeatFilter.Entry

    private let start = Date(timeIntervalSince1970: 1_800_000_000.2504)

    private func entry(_ message: String, category: String = "session", thread: UInt64 = 7, after milliseconds: Double = 0) -> Entry {
        Entry(date: start.addingTimeInterval(milliseconds / 1000), thread: thread, category: category, level: "NOTICE", message: message)
    }

    /// What one filter writes out of several reads of the store, read by read.
    private func writtenByReads(_ reads: [[Entry]], startingAt begun: Date? = nil) -> [[String]] {
        var filter = DiagnosticLogRepeatFilter(after: begun ?? start.addingTimeInterval(-1))
        return reads.map { read in
            let kept = read.filter { filter.keeps($0) }.map { "\($0.category): \($0.message)" }
            filter.endRead()
            return kept
        }
    }

    private func written(_ read: [Entry], startingAt begun: Date? = nil) -> [String] {
        writtenByReads([read], startingAt: begun)[0]
    }

    @Test func anEntryHandedOverTwiceIsWrittenOnce() {
        let read = [
            entry("network path changed"), entry("network path changed"),
            entry("LAN upgrade"), entry("LAN upgrade"), entry("LAN upgrade"),
        ]
        #expect(written(read) == ["session: network path changed", "session: LAN upgrade"])
    }

    @Test func twoDifferentMessagesAtTheSameInstantBothStay() {
        #expect(written([entry("Disconnected"), entry("Reconnecting")]) == ["session: Disconnected", "session: Reconnecting"])
    }

    @Test func theSameMessageAMillisecondLaterStays() {
        #expect(written([entry("probing"), entry("probing", after: 1)]) == ["session: probing", "session: probing"])
    }

    @Test("the same sentence logged twice inside one millisecond is two entries: the store's own time tells them apart")
    func theSameMessageTwiceInsideOneMillisecondStays() {
        #expect(written([entry("Disconnected"), entry("Disconnected", after: 0.003)]) == ["session: Disconnected", "session: Disconnected"])
    }

    @Test func theSameMessageAtTheSameInstantFromAnotherThreadStays() {
        #expect(written([entry("started", thread: 7), entry("started", thread: 9)]) == ["session: started", "session: started"])
    }

    @Test func theSameMessageFromAnotherCategoryStays() {
        #expect(written([entry("started"), entry("started", category: "video")]) == ["session: started", "video: started"])
    }

    @Test func aMessageThatComesBackLaterIsANewEntry() {
        let read = [entry("Disconnected"), entry("Reconnecting", after: 0.01), entry("Disconnected", after: 0.02)]
        #expect(written(read).count == 3)
    }

    @Test func aCopyParkedBehindAnotherEntryOfTheSameInstantIsStillDropped() {
        let read = [entry("Disconnected", thread: 7), entry("Reconnecting", thread: 9), entry("Disconnected", thread: 7)]
        #expect(written(read) == ["session: Disconnected", "session: Reconnecting"])
    }

    @Test("every read hands over the whole log again, and only what is new is written")
    func aLaterReadWritesOnlyWhatIsNew() {
        let first = [entry("Connecting"), entry("Connected", after: 40)]
        let second = first + [entry("Disconnected", after: 9_000)]
        #expect(writtenByReads([first, second]) == [["session: Connecting", "session: Connected"], ["session: Disconnected"]])
    }

    @Test("an entry the store only shows in a later read, older than one already written, is not lost")
    func anEntryThatSurfacesLateIsWritten() {
        let early = entry("frames discarded", category: "video", thread: 9, after: 2)
        let first = [entry("Connecting"), entry("Connected", after: 6)]
        let second = [entry("Connecting"), early, entry("Connected", after: 6)]
        #expect(writtenByReads([first, second]) == [["session: Connecting", "session: Connected"], ["video: frames discarded"]])
    }

    @Test func anEntryFromBeforeTheArchiveStartedIsNotWritten() {
        let read = [entry("left over", after: -5), entry("fresh", after: 5)]
        #expect(written(read, startingAt: start) == ["session: fresh"])
    }

    @Test("what is written is remembered only as far back as an entry can still surface late")
    func anEntryOlderThanTheLateArrivalWindowCountsAsWritten() {
        let window = DiagnosticLogRepeatFilter.lateArrival * 1000
        let first = [entry("Connecting"), entry("Connected", after: window + 5_000)]
        let second = first + [entry("too old to be new", after: 1_000)]
        #expect(writtenByReads([first, second])[1].isEmpty)
    }
}
