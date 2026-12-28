import Testing

@testable import PeeringKit

@Suite("What a capture that should have had its first frame by now is told to be")
struct NoFramesVerdictTests {
    private typealias Verdict = HostVideoEvent.NoFramesVerdict

    @Test("a picture was sent before the wait began, so nothing is wrong however still the screen is now")
    func aPictureThatCameEarlyIsNoFailure() {
        #expect(Verdict(framesEncoded: 1, framesDelivered: 1, idleSamples: 0, mayRecordScreen: true) == nil)
        #expect(Verdict(framesEncoded: 1, framesDelivered: 0, idleSamples: 40, mayRecordScreen: false) == nil)
    }

    @Test("samples without a picture are a working stream over a still screen")
    func onlyIdleSamplesIsAStillScreen() {
        #expect(Verdict(framesEncoded: 0, framesDelivered: 0, idleSamples: 3, mayRecordScreen: true) == .stillScreen)
    }

    @Test("nothing at all is the missing permission when it is missing, else a failure")
    func silenceIsBlamedOnThePermissionFirst() {
        #expect(Verdict(framesEncoded: 0, framesDelivered: 0, idleSamples: 0, mayRecordScreen: false) == .permissionDenied)
        #expect(Verdict(framesEncoded: 0, framesDelivered: 0, idleSamples: 0, mayRecordScreen: true) == .failed)
    }

    @Test("frames that were delivered and never encoded are a failure")
    func deliveredButNeverEncodedIsAFailure() {
        #expect(Verdict(framesEncoded: 0, framesDelivered: 5, idleSamples: 3, mayRecordScreen: true) == .failed)
    }
}
