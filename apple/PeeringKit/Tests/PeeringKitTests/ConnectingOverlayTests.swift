import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The connecting overlay once a leave of it has ended")
struct ConnectingOverlayTests {
    private static let leaving = [
        ConnectingOverlay(isShown: true, isFading: true, isReturning: false),
        ConnectingOverlay(isShown: true, isFading: false, isReturning: true),
        ConnectingOverlay(isShown: true, isFading: true, isReturning: true),
    ]

    @Test("a leave that ran its length takes the overlay away", arguments: leaving)
    func aFinishedLeaveRemovesIt(overlay: ConnectingOverlay) {
        #expect(overlay.after(.finished) == ConnectingOverlay(isShown: false, isFading: false, isReturning: false))
    }

    @Test("a leave called off part way puts the overlay back up whole, so what took it over can be seen and tapped", arguments: leaving)
    func aCalledOffLeaveStandsItBackUp(overlay: ConnectingOverlay) {
        #expect(overlay.after(.calledOff) == ConnectingOverlay(isShown: true, isFading: false, isReturning: false))
    }

    @Test("a leave called off before it began to go changes nothing")
    func aLeaveCalledOffEarlyChangesNothing() {
        let standing = ConnectingOverlay(isShown: true, isFading: false, isReturning: false)
        #expect(standing.after(.calledOff) == standing)
    }

    @Test("a leave that another replaced leaves the overlay to it", arguments: leaving)
    func aReplacedLeaveTouchesNothing(overlay: ConnectingOverlay) {
        #expect(overlay.after(.replaced) == overlay)
    }

    @Test("a leave ends finished only when it ran its length, and called off unless another began")
    func howALeaveEnded() {
        #expect(ConnectingOverlay.leaveEnd(ranItsLength: true, anotherLeaveBegan: false) == .finished)
        #expect(ConnectingOverlay.leaveEnd(ranItsLength: false, anotherLeaveBegan: false) == .calledOff)
        #expect(ConnectingOverlay.leaveEnd(ranItsLength: false, anotherLeaveBegan: true) == .replaced)
    }

    /// Waiting for the code is still a dial to the lifecycle, which left the code entry open under the connecting screen, to be typed blind.
    @Test("a pairing code is never covered, though the dial that asked for it is still in flight", arguments: [true, false])
    func aPairingCodeIsNotCovered(isDialling: Bool) {
        #expect(!ConnectingOverlay.covers(phase: .confirming(code: "123456"), isDialling: isDialling, awaitsPicture: true))
    }

    @Test("a dial is covered before its phase moves, and through the handshake", arguments: [ClientSession.Phase.idle, .connecting, .handshaking])
    func aDialIsCovered(phase: ClientSession.Phase) {
        #expect(ConnectingOverlay.covers(phase: phase, isDialling: true, awaitsPicture: false))
    }

    @Test("a ready session is covered only until its picture arrives", arguments: [true, false])
    func aReadySessionIsCoveredUntilItsPicture(awaitsPicture: Bool) {
        #expect(ConnectingOverlay.covers(phase: .ready, isDialling: false, awaitsPicture: awaitsPicture) == awaitsPicture)
    }

    @Test("a connection that has ended is not covered", arguments: [ClientSession.Phase.idle, .disconnected, .failed("Refused")])
    func anEndedConnectionIsNotCovered(phase: ClientSession.Phase) {
        #expect(!ConnectingOverlay.covers(phase: phase, isDialling: false, awaitsPicture: true))
    }
}
