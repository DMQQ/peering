import Testing

@testable import PeeringKit

@Suite("A Mac that has not come back is not reported again on every poll")
struct ComebackReportingTests {
    @Test func aDialAfterTheLadderGaveUpKeepsTheEndReported() {
        #expect(SessionResume.endStaysReported(afterRetryOf: true, wasReported: true))
    }

    @Test func aRetryInsideTheLadderStartsTheNextStretchUnreported() {
        #expect(!SessionResume.endStaysReported(afterRetryOf: false, wasReported: true))
    }

    @Test func aGiveUpThatReportedNothingStaysUnreported() {
        #expect(!SessionResume.endStaysReported(afterRetryOf: true, wasReported: false))
    }

    @Test func aFailureBeforeTheEndIsReportedStillCounts() {
        #expect(SessionResume.reportsDialFailure(endAlreadyReported: false))
    }

    @Test func aFailureAfterTheEndWasReportedDoesNot() {
        #expect(!SessionResume.reportsDialFailure(endAlreadyReported: true))
    }
}
