import Foundation
import RemoteCore
import Testing
@testable import PeeringKit

struct CaptureStartDecisionTests {
    private let chrome = CaptureSource.window(4_242)
    private let benq = CaptureSource.display(2)

    @Test func aSourceNothingHasStartedIsStarted() {
        let decision = CaptureStartDecision.decide(target: chrome, recorded: nil, running: nil, formatMatches: true)
        #expect(decision == .start)
        #expect(decision.startsCapture)
    }

    @Test func aDifferentSourceIsStartedEvenWhileAnotherRuns() {
        let decision = CaptureStartDecision.decide(target: chrome, recorded: benq, running: benq, formatMatches: true)
        #expect(decision == .start)
    }

    @Test func theRunningSourceAskedForAgainIsNotRestarted() {
        let decision = CaptureStartDecision.decide(target: chrome, recorded: chrome, running: chrome, formatMatches: true)
        #expect(decision == .alreadyCapturing)
        #expect(decision.startsCapture == false)
    }

    @Test func aRecordedSourceThePipelineNoLongerHoldsIsRestarted() {
        let decision = CaptureStartDecision.decide(target: chrome, recorded: chrome, running: nil, formatMatches: true)
        #expect(decision == .restartWedged)
        #expect(decision.startsCapture)
    }

    @Test func theRunningSourceIsRebuiltWhenItsFormatChanged() {
        let decision = CaptureStartDecision.decide(target: chrome, recorded: chrome, running: chrome, formatMatches: false)
        #expect(decision == .start)
    }
}
