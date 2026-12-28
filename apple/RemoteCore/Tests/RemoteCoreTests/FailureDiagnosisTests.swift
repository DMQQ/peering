import Foundation
import Testing
@testable import RemoteCore

struct FailureDiagnosisTests {
    @Test func aLostPictureIsTheVideoStage() {
        #expect(ConnectStage.atFailure(tracked: .streaming, reason: .videoLost) == .video)
    }

    @Test func stagesAreOrderedByHowFarTheSessionGot() {
        #expect(ConnectStage.resolving < .connecting)
        #expect(ConnectStage.pairing < .ready)
        #expect(ConnectStage.streaming < .video)
    }

    @Test func agesAreMeasuredBackFromNowInMilliseconds() {
        let diagnosis = FailureDiagnosis.make(
            trackedStage: .streaming, reason: .unresponsive,
            now: 100, lastPictureAt: 98.5, lastReplyAt: 91, roundTripMilliseconds: 41.6, millisecondsToReady: 820
        )
        #expect(diagnosis.lastFrameAgeMilliseconds == 1500)
        #expect(diagnosis.lastPongAgeMilliseconds == 9000)
        #expect(diagnosis.roundTripMilliseconds == 42)
        #expect(diagnosis.millisecondsToReady == 820)
        #expect(diagnosis.stage == .streaming)
    }

    @Test func aMissingStampIsAMissingAgeNotZero() {
        let diagnosis = FailureDiagnosis.make(
            trackedStage: .ready, reason: .unresponsive,
            now: 10, lastPictureAt: nil, lastReplyAt: nil, roundTripMilliseconds: nil, millisecondsToReady: nil
        )
        #expect(diagnosis.lastFrameAgeMilliseconds == nil)
        #expect(diagnosis.lastPongAgeMilliseconds == nil)
        #expect(diagnosis.roundTripMilliseconds == nil)
    }

    @Test func aStampAheadOfNowIsClampedAtZero() {
        let diagnosis = FailureDiagnosis.make(
            trackedStage: .ready, reason: .other,
            now: 10, lastPictureAt: 10.2, lastReplyAt: nil, roundTripMilliseconds: nil, millisecondsToReady: nil
        )
        #expect(diagnosis.lastFrameAgeMilliseconds == 0)
    }
}
