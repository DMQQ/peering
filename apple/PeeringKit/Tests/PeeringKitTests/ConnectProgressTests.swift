import Testing

@testable import PeeringKit

@Suite("How far along a connection looks")
struct ConnectProgressTests {
    @Test func theLastStepIsTheOnlyOneThatReachesFull() {
        #expect(ConnectProgress.fraction(stage: 3, secondsInStage: 0) == 1)
        for stage in 0...2 {
            #expect(ConnectProgress.fraction(stage: stage, secondsInStage: 10_000) < 1)
        }
    }

    @Test func aPendingStepCreepsButNeverReachesTheNextStepsFloor() {
        for stage in 0...2 {
            let late = ConnectProgress.fraction(stage: stage, secondsInStage: 10_000)
            let nextStart = ConnectProgress.fraction(stage: stage + 1, secondsInStage: 0)
            #expect(late < nextStart)
        }
    }

    @Test func timeInAStepOnlyMovesTheFigureForward() {
        var last = -1.0
        for seconds in stride(from: 0.0, through: 6, by: 0.25) {
            let now = ConnectProgress.fraction(stage: 1, secondsInStage: seconds)
            #expect(now >= last)
            last = now
        }
    }

    @Test func eachStepStartsAboveWhereThePreviousOneCouldEnd() {
        for stage in 0...2 {
            #expect(ConnectProgress.fraction(stage: stage + 1, secondsInStage: 0) > ConnectProgress.fraction(stage: stage, secondsInStage: 10_000))
        }
    }

    @Test func aStageOutsideTheRangeIsClamped() {
        #expect(ConnectProgress.fraction(stage: -2, secondsInStage: 0) == ConnectProgress.fraction(stage: 0, secondsInStage: 0))
        #expect(ConnectProgress.fraction(stage: 9, secondsInStage: 0) == 1)
    }
}
