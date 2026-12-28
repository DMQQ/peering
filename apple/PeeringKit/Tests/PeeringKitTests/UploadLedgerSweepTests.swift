import Testing

@testable import PeeringKit

@Suite("The idle sweep is started by one caller, runs while a file is still arriving, and is ended by the sweep that finds none")
struct UploadLedgerSweepTests {
    private typealias Ledger = UploadLedger<String, String>

    @Test func theFirstFileStartsTheSweepAndASecondDoesNotStartAnother() {
        var ledger = Ledger()
        _ = ledger.open("a", transfer: "transfer-a", expected: 10, now: 0)
        let first = ledger.sweepShouldStart()
        _ = ledger.open("b", transfer: "transfer-b", expected: 10, now: 1)
        let second = ledger.sweepShouldStart()

        #expect(first)
        #expect(!second)
    }

    @Test func theSweepGoesOnWhileAFileIsStillArriving() {
        var ledger = Ledger()
        _ = ledger.open("a", transfer: "transfer-a", expected: 10, now: 0)
        _ = ledger.sweepShouldStart()

        let ends = ledger.sweepShouldEnd()

        #expect(!ends)
    }

    @Test func theSweepThatFindsNothingLeftEndsItOnce() {
        var ledger = Ledger()
        _ = ledger.open("a", transfer: "transfer-a", expected: 10, now: 0)
        _ = ledger.sweepShouldStart()
        _ = ledger.abandon("a")

        let ends = ledger.sweepShouldEnd()
        let endsAgain = ledger.sweepShouldEnd()

        #expect(ends)
        #expect(!endsAgain)
    }

    @Test func aFileOpenedAfterTheSweepEndedStartsItAgain() {
        var ledger = Ledger()
        _ = ledger.open("a", transfer: "transfer-a", expected: 10, now: 0)
        _ = ledger.sweepShouldStart()
        _ = ledger.abandon("a")
        _ = ledger.sweepShouldEnd()
        _ = ledger.open("b", transfer: "transfer-b", expected: 10, now: 60)

        let startsAgain = ledger.sweepShouldStart()

        #expect(startsAgain)
    }

    @Test func anEmptyLedgerWithNoSweepRunningHasNothingToEnd() {
        var ledger = Ledger()

        let ends = ledger.sweepShouldEnd()

        #expect(!ends)
    }
}
