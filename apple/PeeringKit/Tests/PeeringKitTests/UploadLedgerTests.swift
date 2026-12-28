import Testing

@testable import PeeringKit

@Suite("A file a phone sends is counted piece by piece, and refused the moment its count cannot come out right")
struct UploadLedgerTests {
    private typealias Ledger = UploadLedger<String, String>

    private func opened(_ key: String = "a", expected: Int, in ledger: inout Ledger, now: Double = 0) {
        _ = ledger.open(key, transfer: "transfer-\(key)", expected: expected, now: now)
    }

    private func refusal(_ piece: Ledger.Piece) -> (Ledger.Refusal, String?)? {
        if case .refused(let refusal, let abandoned) = piece { return (refusal, abandoned) }
        return nil
    }

    @Test func aPieceOfAFileNobodyOpenedIsRefusedWithNothingToDiscard() {
        var ledger = Ledger()

        let refused = refusal(ledger.accept(10, isLast: false, for: "a", now: 0))

        #expect(refused?.0 == .notOpen)
        #expect(refused?.1 == nil)
    }

    @Test func piecesAreTakenUntilTheOneThatCompletesTheDeclaredSize() {
        var ledger = Ledger()
        opened(expected: 30, in: &ledger)

        guard case .more("transfer-a") = ledger.accept(20, isLast: false, for: "a", now: 1) else {
            Issue.record("the first piece was not taken")
            return
        }
        guard case .last("transfer-a") = ledger.accept(10, isLast: true, for: "a", now: 2) else {
            Issue.record("the piece that completes the file did not close it")
            return
        }
        #expect(ledger.isEmpty)
    }

    @Test func anEmptyFileIsOnePieceOfNothing() {
        var ledger = Ledger()
        opened(expected: 0, in: &ledger)

        guard case .last = ledger.accept(0, isLast: true, for: "a", now: 0) else {
            Issue.record("an empty file was not closed by its one empty piece")
            return
        }
    }

    @Test func moreThanTheDeclaredSizeEndsTheTransfer() {
        var ledger = Ledger()
        opened(expected: 30, in: &ledger)
        _ = ledger.accept(20, isLast: false, for: "a", now: 0)

        let refused = refusal(ledger.accept(11, isLast: false, for: "a", now: 0))

        #expect(refused?.0 == .overshoot)
        #expect(refused?.1 == "transfer-a")
        #expect(ledger.isEmpty)
    }

    @Test func aLastPieceThatComesShortEndsTheTransferAndGivesItsBytesBack() {
        var ledger = Ledger()
        opened(expected: 30, in: &ledger)

        let refused = refusal(ledger.accept(20, isLast: true, for: "a", now: 0))

        #expect(refused?.0 == .short)
        #expect(refused?.1 == "transfer-a")
        #expect(ledger.isEmpty)
        #expect(ledger.queuedBytes == 0)
    }

    @Test func bytesTheDiskHasNotTakenYetCountAgainstTheNextPiece() {
        var ledger = Ledger(maximumQueuedBytes: 25)
        opened(expected: 100, in: &ledger)
        _ = ledger.accept(20, isLast: false, for: "a", now: 0)

        let refused = refusal(ledger.accept(10, isLast: false, for: "a", now: 0))

        #expect(refused?.0 == .diskBehind)
        #expect(refused?.1 == "transfer-a")
        #expect(ledger.isEmpty)
    }

    @Test func aPieceFitsAgainOnceTheDiskHasTakenTheOneBefore() {
        var ledger = Ledger(maximumQueuedBytes: 25)
        opened(expected: 100, in: &ledger)
        _ = ledger.accept(20, isLast: false, for: "a", now: 0)

        ledger.written(20)

        guard case .more = ledger.accept(20, isLast: false, for: "a", now: 0) else {
            Issue.record("the piece was refused though the disk had caught up")
            return
        }
        #expect(ledger.queuedBytes == 20)
    }

    @Test func oneTransferTooManyIsTurnedAway() {
        var ledger = Ledger(maximumTransfers: 2)
        opened("a", expected: 1, in: &ledger)
        opened("b", expected: 1, in: &ledger)

        guard case .busy = ledger.open("c", transfer: "transfer-c", expected: 1, now: 0) else {
            Issue.record("a third transfer was opened past the limit of two")
            return
        }
    }

    /// The phone starts a file over by opening it again, and that must work at the limit too.
    @Test func openingAFileAgainStartsItOverAndHandsBackTheOldTransfer() {
        var ledger = Ledger(maximumTransfers: 1)
        opened(expected: 30, in: &ledger)
        _ = ledger.accept(20, isLast: false, for: "a", now: 0)

        guard case .opened(replaced: "transfer-a") = ledger.open("a", transfer: "again", expected: 30, now: 0) else {
            Issue.record("the transfer it replaced was not handed back")
            return
        }
        guard case .more("again") = ledger.accept(20, isLast: false, for: "a", now: 0) else {
            Issue.record("the new transfer did not start from nothing")
            return
        }
    }

    @Test func aTransferThatSendsNothingForTheLimitIsDropped() {
        var ledger = Ledger(idleLimit: 90)
        opened("quiet", expected: 100, in: &ledger, now: 0)
        opened("busy", expected: 100, in: &ledger, now: 0)
        _ = ledger.accept(10, isLast: false, for: "busy", now: 60)

        let dropped = ledger.dropIdle(now: 90)

        #expect(dropped.map(\.key) == ["quiet"])
        #expect(dropped.map(\.transfer) == ["transfer-quiet"])
        #expect(refusal(ledger.accept(1, isLast: false, for: "quiet", now: 91))?.0 == .notOpen)
        #expect(!ledger.isEmpty)
    }

    @Test func aClientThatLeavesTakesOnlyItsOwnTransfers() {
        var ledger = Ledger()
        opened("mine", expected: 1, in: &ledger)
        opened("theirs", expected: 1, in: &ledger)

        let abandoned = ledger.abandonAll { key, _ in key == "mine" }

        #expect(abandoned == ["transfer-mine"])
        #expect(ledger.abandon("theirs") == "transfer-theirs")
        #expect(ledger.isEmpty)
    }
}
