import Testing
@testable import PeeringKit

struct DeferredSoundTests {
    private let start = ContinuousClock.now

    /// With the sound asked for in the start, the picture waited 14 to 94 seconds on a loaded Mac for the system to list the processes whose sound to leave out.
    @Test func aStreamThatWantsSoundOwesItFromTheMomentThePictureStarts() {
        let sound = DeferredSound(wanted: true, pictureStartedAt: start)
        #expect(sound.isOwed)
    }

    @Test func aStreamThatWantsNoSoundOwesNone() {
        var sound = DeferredSound(wanted: false, pictureStartedAt: start)
        #expect(sound.isOwed == false)
        #expect(sound.joined(at: start + .seconds(1)) == nil)
    }

    @Test func joiningSaysHowLongAfterThePictureAndSettlesTheDebt() {
        var sound = DeferredSound(wanted: true, pictureStartedAt: start)
        #expect(sound.joined(at: start + .milliseconds(130)) == .milliseconds(130))
        #expect(sound.isOwed == false)
        #expect(sound.joined(at: start + .seconds(5)) == nil)
    }
}
