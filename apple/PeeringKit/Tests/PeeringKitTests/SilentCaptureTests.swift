import Testing
@testable import PeeringKit

struct SilentCaptureTests {
    @Test func aStreamQuietPastTheBoundIsNotBelieved() {
        #expect(SilentCapture.isSilent(quietFor: SilentCapture.bound + .milliseconds(1)))
        #expect(SilentCapture.isSilent(quietFor: .seconds(94)))
    }

    @Test func aStreamThatHandedOverASampleLatelyIsBelieved() {
        #expect(SilentCapture.isSilent(quietFor: .milliseconds(40)) == false)
        #expect(SilentCapture.isSilent(quietFor: SilentCapture.bound) == false)
    }

    /// An arrangement or a generated stream keeps no such clock, and restarting it on every attach would cost more than believing it.
    @Test func aSourceThatCannotSayIsBelieved() {
        #expect(SilentCapture.isSilent(quietFor: nil) == false)
    }
}
