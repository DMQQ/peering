import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The cover a relaunch opens on")
struct RelaunchCoverTests {
    private let failed = ClientSession.Phase.failed("The Mac did not answer in time.")

    @Test("a relaunch is under way before there is a session and through every step of the dial")
    func underWayUntilReady() {
        #expect(RelaunchCover.outcome(phase: .idle, isBeingPutBack: false) == .underWay)
        #expect(RelaunchCover.outcome(phase: .connecting, isBeingPutBack: true) == .underWay)
        #expect(RelaunchCover.outcome(phase: .handshaking, isBeingPutBack: true) == .underWay)
    }

    @Test("a failed attempt that is being retried is still the reconnect")
    func aRetriedFailureIsStillUnderWay() {
        #expect(RelaunchCover.outcome(phase: failed, isBeingPutBack: true) == .underWay)
    }

    @Test("a failure with nothing retrying ends the relaunch with its reason")
    func aFailureWithNothingBehindItEndsTheRelaunch() {
        #expect(RelaunchCover.outcome(phase: failed, isBeingPutBack: false) == .failed("The Mac did not answer in time."))
    }

    @Test("a relaunch that fails once and then succeeds goes from under way to ready")
    func failsOnceThenSucceeds() {
        let outcomes = [
            RelaunchCover.outcome(phase: .connecting, isBeingPutBack: true),
            RelaunchCover.outcome(phase: failed, isBeingPutBack: true),
            RelaunchCover.outcome(phase: .handshaking, isBeingPutBack: true),
            RelaunchCover.outcome(phase: .ready, isBeingPutBack: false),
        ]
        #expect(outcomes == [.underWay, .underWay, .underWay, .ready])
    }

    @Test("the hold cap takes the cover away from a Mac that has not answered, and leaves it once retries or a failure are being told")
    func theCapIsForAMacThatHasNotAnswered() {
        #expect(RelaunchCover.leavesAtCap(failureIsShown: false, attempt: 0))
        #expect(!RelaunchCover.leavesAtCap(failureIsShown: false, attempt: 2))
        #expect(!RelaunchCover.leavesAtCap(failureIsShown: true, attempt: 0))
    }

    @Test("the cover says the session is back only over a picture, or where none will ever be drawn")
    func theFinishNeedsAPicture() {
        #expect(RelaunchCover.playsFinish(pictureHasArrived: true, drawsNoPicture: false))
        #expect(RelaunchCover.playsFinish(pictureHasArrived: false, drawsNoPicture: true))
        #expect(!RelaunchCover.playsFinish(pictureHasArrived: false, drawsNoPicture: false))
    }
}
