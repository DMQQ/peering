import Foundation
import Testing
@testable import PeeringKit

struct DiagnosticLogRepeatFilterTests {
    private struct Entry {
        let date: Date
        let category: String
        let message: String
    }

    /// Mid-millisecond, so a step of a millisecond lands in the next one whatever the rounding of the sum.
    private let start = Date(timeIntervalSince1970: 1_800_000_000.2504)

    private func entry(_ message: String, category: String = "session", after milliseconds: Double = 0) -> Entry {
        Entry(date: start.addingTimeInterval(milliseconds / 1000), category: category, message: message)
    }

    private func written(_ entries: [Entry]) -> [String] {
        var filter = DiagnosticLogRepeatFilter()
        return entries
            .filter { filter.keeps(date: $0.date, category: $0.category, message: $0.message) }
            .map { "\($0.category): \($0.message)" }
    }

    @Test func anEntryHandedOverTwiceIsWrittenOnce() {
        let read = [
            entry("network path changed"), entry("network path changed"),
            entry("LAN upgrade"), entry("LAN upgrade"), entry("LAN upgrade"),
        ]
        #expect(written(read) == ["session: network path changed", "session: LAN upgrade"])
    }

    @Test func twoDifferentMessagesInTheSameMillisecondBothStay() {
        #expect(written([entry("Disconnected"), entry("Reconnecting")]) == ["session: Disconnected", "session: Reconnecting"])
    }

    @Test func theSameMessageAMillisecondLaterStays() {
        #expect(written([entry("probing"), entry("probing", after: 1)]) == ["session: probing", "session: probing"])
    }

    @Test func theSameMessageFromAnotherCategoryStays() {
        #expect(written([entry("started"), entry("started", category: "video")]) == ["session: started", "video: started"])
    }

    @Test func onlyTheEntryKeptJustBeforeCountsAsAlreadyWritten() {
        let read = [entry("Disconnected"), entry("Reconnecting"), entry("Disconnected")]
        #expect(written(read).count == 3)
    }

    @Test("copies inside one written millisecond are one entry, since the file could not tell them apart")
    func copiesWithinTheWrittenMillisecond() {
        #expect(written([entry("Disconnected"), entry("Disconnected", after: 0.3)]) == ["session: Disconnected"])
    }

    @Test func aCopyArrivingInTheNextReadIsStillDropped() {
        var firstRead = DiagnosticLogRepeatFilter()
        let last = entry("Disconnected")
        let keptFirst = firstRead.keeps(date: last.date, category: last.category, message: last.message)
        var nextRead = firstRead
        let keptAgain = nextRead.keeps(date: last.date, category: last.category, message: last.message)
        #expect(keptFirst)
        #expect(!keptAgain)
    }
}
