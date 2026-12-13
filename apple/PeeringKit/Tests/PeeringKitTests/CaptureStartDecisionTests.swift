import Foundation
import RemoteCore
import Testing
@testable import PeeringKit

struct CaptureStartDecisionTests {
    private let chrome = CaptureSource.window(4_242)
    private let benq = CaptureSource.display(2)

    @Test func aSourceNothingHasStartedIsStarted() {
        let decision = CaptureStartDecision.decide(target: chrome, live: nil, held: nil, formatMatches: true)
        #expect(decision == .start)
        #expect(decision.startsCapture)
    }

    @Test func aDifferentSourceIsStartedEvenWhileAnotherRuns() {
        let decision = CaptureStartDecision.decide(target: chrome, live: benq, held: benq, formatMatches: true)
        #expect(decision == .start)
    }

    @Test func theRunningSourceAskedForAgainIsNotRestarted() {
        let decision = CaptureStartDecision.decide(target: chrome, live: chrome, held: chrome, formatMatches: true)
        #expect(decision == .alreadyCapturing)
        #expect(decision.startsCapture == false)
    }

    @Test func aLiveSourceThePipelineNoLongerHoldsIsRestarted() {
        let decision = CaptureStartDecision.decide(target: chrome, live: chrome, held: nil, formatMatches: true)
        #expect(decision == .restartWedged)
        #expect(decision.startsCapture)
    }

    @Test func aPipelineHoldingAnotherSourceThanTheLiveOneIsRestarted() {
        let decision = CaptureStartDecision.decide(target: chrome, live: chrome, held: benq, formatMatches: true)
        #expect(decision == .restartWedged)
    }

    @Test func theRunningSourceIsRebuiltWhenItsFormatChanged() {
        let decision = CaptureStartDecision.decide(target: chrome, live: chrome, held: chrome, formatMatches: false)
        #expect(decision == .start)
    }
}
