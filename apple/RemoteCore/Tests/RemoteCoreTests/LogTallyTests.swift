import Testing

@testable import RemoteCore

@Suite("Log tally")
struct LogTallyTests {
    private let start = ContinuousClock.now

    @Test("the first event is said at once, so the log shows when the repeating began")
    func theFirstEventIsSaidAtOnce() {
        var tally = LogTally(every: .seconds(5))
        let answer1 = tally.note("probing", at: start)
        #expect(answer1 == "probing once")
    }

    @Test func eventsInsideTheIntervalAreCountedAndNotSaid() {
        var tally = LogTally(every: .seconds(5))
        _ = tally.note("probing", at: start)
        let answer2 = tally.note("probing", at: start + .seconds(1))
        #expect(answer2 == nil)
        let answer3 = tally.note("knocking", at: start + .seconds(4))
        #expect(answer3 == nil)
    }

    @Test func theSummaryCarriesTheCountsSinceTheLastOne() {
        var tally = LogTally(every: .seconds(5))
        _ = tally.note("probing", at: start)
        for second in 1...4 { _ = tally.note("probing", at: start + .seconds(second)) }
        _ = tally.note("knocking", at: start + .seconds(4))
        let answer4 = tally.note("probing", at: start + .seconds(5))
        #expect(answer4 == "probing 5 times, knocking once")
        let answer5 = tally.note("probing", at: start + .seconds(6))
        #expect(answer5 == nil)
        let answer6 = tally.note("probing", at: start + .seconds(10))
        #expect(answer6 == "probing twice")
    }

    @Test("what was counted and never said is handed over when the repeating ends")
    func theRestIsTakenAtTheEnd() {
        var tally = LogTally(every: .seconds(5))
        _ = tally.note("probing", at: start)
        _ = tally.note("probing", at: start + .seconds(1))
        _ = tally.note("probing", at: start + .seconds(2))
        let answer7 = tally.takeRest()
        #expect(answer7 == "probing twice")
        let answer8 = tally.takeRest()
        #expect(answer8 == nil)
    }

    @Test func afterALongQuietSpellTheNextEventIsSaidAtOnce() {
        var tally = LogTally(every: .seconds(5))
        _ = tally.note("probing", at: start)
        let answer9 = tally.note("probing", at: start + .seconds(600))
        #expect(answer9 == "probing once")
    }
}
