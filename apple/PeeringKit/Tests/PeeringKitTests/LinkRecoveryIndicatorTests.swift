import Foundation
import Testing

@testable import PeeringKit

@Suite("Showing that the session is reconnecting")
struct LinkRecoveryIndicatorTests {
    private let start = ContinuousClock.now

    private func at(_ seconds: Double) -> ContinuousClock.Instant { start + .milliseconds(Int(seconds * 1000)) }

    private func signals(ready: Bool = true, stalled: Bool = false, putBack: Bool = false, canMove: Bool = false, attempt: Int = 0, overRelay: Bool? = nil, answeredAt: Double? = nil, frames: Int? = nil) -> LinkRecoveryIndicator.Signals {
        LinkRecoveryIndicator.Signals(isReady: ready, isStalled: stalled, isBeingPutBack: putBack, canMoveToRelay: canMove, attempt: attempt, overRelay: overRelay, lastAnswerAt: answeredAt.map(at), framesDelivered: frames)
    }

    @Test("a healthy session shows nothing")
    func quietWhenHealthy() {
        var indicator = LinkRecoveryIndicator()
        #expect(indicator.update(signals(answeredAt: 0), now: at(1)) == nil)
        #expect(indicator.stage == nil)
    }

    @Test("an answer with no new picture keeps the indicator up, and a picture brings it down")
    func anAnswerWithoutAPictureIsNotRecovery() {
        var indicator = LinkRecoveryIndicator()
        _ = indicator.update(signals(stalled: true, canMove: true, answeredAt: 0, frames: 100), now: at(1))
        _ = indicator.update(signals(answeredAt: 1.5, frames: 100), now: at(2))
        _ = indicator.update(signals(answeredAt: 1.5, frames: 100), now: at(3))
        #expect(indicator.stage != nil)
        _ = indicator.update(signals(answeredAt: 1.5, frames: 101), now: at(3.1))
        _ = indicator.update(signals(answeredAt: 1.5, frames: 101), now: at(3.8))
        #expect(indicator.stage == nil)
    }

    @Test("a link that answers but sends no picture is let go after the picture wait")
    func aStillScreenIsNotHeldForever() {
        var indicator = LinkRecoveryIndicator()
        _ = indicator.update(signals(stalled: true, canMove: true, answeredAt: 0, frames: 100), now: at(1))
        _ = indicator.update(signals(answeredAt: 1.5, frames: 100), now: at(2))
        _ = indicator.update(signals(answeredAt: 1.5, frames: 100), now: at(6.5))
        #expect(indicator.stage == nil)
    }

    @Test("a quiet LAN session that the relay can take says it is moving there")
    func stallOnTheLANMovesToRelay() {
        var indicator = LinkRecoveryIndicator()
        _ = indicator.update(signals(stalled: true, canMove: true), now: at(1))
        #expect(indicator.stage == .movingToRelay)
    }

    @Test("the stall clearing on a picture with no answer keeps the indicator up")
    func aKeyframeAloneIsNotRecovery() {
        var indicator = LinkRecoveryIndicator()
        _ = indicator.update(signals(stalled: true, canMove: true, answeredAt: 0), now: at(1))
        _ = indicator.update(signals(answeredAt: 0), now: at(2.4))
        #expect(indicator.stage == .waitingForMac)
    }

    @Test("a stall, a failed move and a redial read as one reconnect")
    func oneReconnectAcrossTheRedial() {
        var indicator = LinkRecoveryIndicator()
        _ = indicator.update(signals(stalled: true, canMove: true), now: at(1))
        _ = indicator.update(signals(), now: at(2.4))
        _ = indicator.update(signals(stalled: true), now: at(3))
        _ = indicator.update(signals(ready: false, putBack: true, attempt: 1, overRelay: true), now: at(7))
        #expect(indicator.stage == .redialling(attempt: 1, overRelay: true))
        _ = indicator.update(signals(), now: at(8.5))
        #expect(indicator.stage == .redialling(attempt: 1, overRelay: true))
    }

    @Test("an answer after the indicator went up brings it down once the link stays healthy")
    func comesDownAfterTheHold() {
        var indicator = LinkRecoveryIndicator()
        _ = indicator.update(signals(stalled: true), now: at(1))
        let recheck = indicator.update(signals(answeredAt: 2), now: at(2))
        #expect(recheck == at(2.6))
        #expect(indicator.stage != nil)
        #expect(indicator.update(signals(answeredAt: 2), now: at(2.6)) == nil)
        #expect(indicator.stage == nil)
    }

    @Test("a stall during the hold starts the wait again")
    func aStallInTheHoldRestartsIt() {
        var indicator = LinkRecoveryIndicator()
        _ = indicator.update(signals(stalled: true), now: at(1))
        _ = indicator.update(signals(answeredAt: 2), now: at(2))
        _ = indicator.update(signals(stalled: true, answeredAt: 2), now: at(2.3))
        let recheck = indicator.update(signals(answeredAt: 3), now: at(3))
        #expect(recheck == at(3.6))
    }

    @Test("a session that ended for good takes the indicator down for the failure screen")
    func endedSessionClears() {
        var indicator = LinkRecoveryIndicator()
        _ = indicator.update(signals(stalled: true), now: at(1))
        _ = indicator.update(signals(ready: false), now: at(2))
        #expect(indicator.stage == nil)
    }
}
