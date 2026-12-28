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
}
