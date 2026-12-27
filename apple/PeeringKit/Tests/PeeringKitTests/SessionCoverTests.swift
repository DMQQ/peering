import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Which screen covers the session's picture")
struct SessionCoverTests {
    private let dropped = SessionCoverScript.dropped

    @Test("a healthy session with its picture has nothing over it")
    func nothingCoversAHealthySession() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0), at: 1)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen.isEmpty)
    }

    @Test("a drop in use is told by the reconnecting screen alone, through failed attempts, until the picture is back")
    func aDropInUseStaysOnTheReconnectingScreen() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0), at: 1)
        surface.look(.facts(dropped, putBack: true, attempt: 1), at: 2)
        #expect(surface.cover.reconnect?.origin == .dropped)
        #expect(surface.cover.reconnect?.showsAtOnce == false)
        surface.look(.facts(.idle, dialling: true, putBack: true, comingBack: true, attempt: 1), at: 2.3)
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, attempt: 1), at: 2.4)
        surface.look(.facts(dropped, putBack: true, comingBack: true, attempt: 2), at: 4)
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, attempt: 2), at: 5)
        surface.look(.facts(.handshaking, putBack: true, comingBack: true, attempt: 2), at: 5.2)
        surface.look(.facts(comingBack: true), at: 5.4)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 5.8), at: 5.8)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 5.8), at: 6.2)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a redial that is ready before its first picture keeps the reconnecting screen")
    func aRedialReadyBeforeItsPictureIsStillReconnecting() {
        var surface = SessionCoverScript()
        surface.look(.facts(dropped, putBack: true, attempt: 1), at: 1)
        surface.look(.facts(comingBack: true, answeredAt: 2), at: 2)
        surface.look(.facts(comingBack: true, answeredAt: 2), at: 2.4)
        #expect(surface.cover.screen == .reconnecting)
        #expect(surface.cover.reconnect?.pictureIsBack == false)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a stall is told by the reconnecting screen and ends once the Mac answers and a picture follows")
    func aStallIsToldByTheReconnectingScreen() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0), at: 1)
        surface.look(.facts(stalled: true, answeredAt: 0), at: 3)
        #expect(surface.cover.reconnect?.stage == .waitingForMac)
        #expect(surface.cover.reconnect?.origin == .dropped)
        #expect(surface.cover.reconnect?.pictureIsBack == false)
        let recheck = surface.look(.facts(answeredAt: 4), at: 4)
        #expect(recheck == surface.instant(4.3))
        surface.look(.facts(frames: 6, answeredAt: 4), at: 4.3)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a move onto the relay and the redial after it are one reconnecting screen")
    func aMoveOntoTheRelayIsOneReconnect() {
        var surface = SessionCoverScript()
        surface.look(.facts(stalled: true, canMove: true, answeredAt: 0), at: 1)
        #expect(surface.cover.reconnect?.stage == .movingToRelay)
        surface.look(.facts(dropped, putBack: true, attempt: 1, overRelay: true), at: 5)
        #expect(surface.cover.reconnect?.stage == .redialling(attempt: 1, overRelay: true))
        #expect(surface.cover.reconnect?.origin == .dropped)
        surface.look(.facts(comingBack: true, frames: 6, overRelay: true, answeredAt: 7), at: 7)
        surface.look(.facts(comingBack: true, frames: 6, overRelay: true, answeredAt: 7), at: 7.3)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a drop followed by a trip to the background comes back to the same reconnecting screen")
    func aTripToTheBackgroundKeepsTheReconnectingScreen() {
        var surface = SessionCoverScript()
        surface.look(.facts(dropped, putBack: true, attempt: 1), at: 1)
        surface.look(.facts(dropped, putBack: true, inFront: false, attempt: 1), at: 3)
        surface.look(.facts(dropped, putBack: true, returning: true, attempt: 1), at: 60)
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, returning: true, attempt: 1), at: 60.2)
        #expect(surface.cover.screen == .reconnecting)
        #expect(surface.cover.reconnect?.origin == .dropped)
        surface.look(.facts(comingBack: true, returning: true, frames: 6, answeredAt: 61), at: 61)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 61), at: 61.3)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a return to the app after the session ended while away is a reconnect with nothing lost in front of the person")
    func aReturnFromTheBackgroundIsAReconnect() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0), at: 1)
        surface.look(.facts(.disconnected, putBack: true, inFront: false, attempt: 1), at: 30)
        surface.look(.facts(.disconnected, putBack: true, returning: true, attempt: 1), at: 600)
        #expect(surface.cover.screen == .reconnecting)
        #expect(surface.cover.reconnect?.origin == .reopened)
        #expect(surface.cover.reconnect?.showsAtOnce == false)
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, returning: true, attempt: 1), at: 600.1)
        surface.look(.facts(dropped, putBack: true, comingBack: true, returning: true, attempt: 2), at: 610)
        surface.look(.facts(.idle, dialling: true, putBack: true, comingBack: true, returning: true, attempt: 2), at: 612)
        surface.look(.facts(.handshaking, putBack: true, comingBack: true, returning: true, attempt: 2), at: 612.4)
        surface.look(.facts(comingBack: true, returning: true), at: 612.6)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 613), at: 613)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 613), at: 613.3)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a return first seen in front is told the same way as one that was noticed while away")
    func aReturnSeenOnlyInFrontIsReopened() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0), at: 1)
        surface.look(.facts(.disconnected, putBack: true, returning: true, attempt: 1), at: 600)
        #expect(surface.cover.reconnect?.origin == .reopened)
    }

    @Test("a return that is back with its picture inside the grace has nothing to show")
    func aQuickReturnShowsNothing() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0), at: 1)
        surface.look(.facts(.disconnected, putBack: true, returning: true, attempt: 1), at: 600)
        #expect(surface.cover.reconnect?.showsAtOnce == false)
        surface.look(.facts(comingBack: true, returning: true, frames: 6), at: 600.3)
        #expect(surface.cover.reconnect?.pictureIsBack == true)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 600.9), at: 600.9)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 600.9), at: 601.2)
        #expect(surface.cover.screen == nil)
        #expect(!surface.screensSeen.contains(.connecting))
    }

    @Test("a first connection that is ready before its picture has the connecting sequence until the picture arrives")
    func aFirstConnectionWaitsOnTheConnectingSequence() {
        var surface = SessionCoverScript()
        surface.look(.facts(frames: 0), at: 0)
        #expect(surface.cover.screen == .connecting)
        #expect(surface.cover.connectingStep(phase: .ready, framesArrived: 0) == 2)
        surface.look(.facts(frames: 0, stalled: true), at: 2)
        #expect(surface.cover.screen == .connecting)
        surface.look(.facts(frames: 1, answeredAt: 3), at: 3)
        #expect(surface.cover.connectingStep(phase: .ready, framesArrived: 1) == 3)
        surface.cover.connectingFinished()
        surface.look(.facts(frames: 1, answeredAt: 3), at: 4)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.connecting])
    }

    @Test("a connection told by the app's connecting screen carries on with the sequence, also when the app dialled it")
    func underTheConnectingScreenTheSequenceCarriesOn() {
        var surface = SessionCoverScript()
        surface.look(.facts(comingBack: true, underConnecting: true, frames: 0), at: 0)
        #expect(surface.cover.screen == .connecting)
        surface.look(.facts(comingBack: true, frames: 0), at: 3)
        #expect(surface.cover.screen == .connecting)
        #expect(surface.screensSeen == [.connecting])
    }

    @Test("a first connection that drops before its picture keeps the connecting sequence through the redial")
    func aFirstConnectionThatDropsKeepsItsSequence() {
        var surface = SessionCoverScript()
        surface.look(.facts(frames: 0), at: 0)
        surface.look(.facts(dropped, putBack: true, frames: 0, attempt: 1), at: 1)
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, frames: 0, attempt: 1), at: 2)
        #expect(surface.cover.connectingStep(phase: .connecting, framesArrived: 0) == 0)
        surface.look(.facts(.handshaking, putBack: true, comingBack: true, frames: 0, attempt: 1), at: 2.2)
        #expect(surface.cover.connectingStep(phase: .handshaking, framesArrived: 0) == 1)
        surface.look(.facts(comingBack: true, frames: 0), at: 2.4)
        #expect(surface.cover.screen == .connecting)
        #expect(surface.screensSeen == [.connecting])
    }

    @Test("the connecting sequence comes down when its attempt ends with nothing retrying")
    func theSequenceEndsWithItsAttempt() {
        var surface = SessionCoverScript()
        surface.look(.facts(frames: 0), at: 0)
        surface.look(.facts(dropped, frames: 0), at: 1)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.connecting])
    }

    @Test("a redial under the app's connecting screen raises nothing of its own until that screen has left")
    func nothingIsRaisedUnderTheConnectingScreen() {
        var surface = SessionCoverScript()
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, underConnecting: true), at: 0)
        #expect(surface.cover.screen == nil)
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true), at: 1)
        #expect(surface.cover.screen == .reconnecting)
    }

    @Test("a session put back that is ready before anything has been drawn stays on the reconnecting screen through a stall, until its picture")
    func aSessionPutBackWaitsForItsPictureThroughAStall() {
        var surface = SessionCoverScript()
        surface.look(.facts(comingBack: true, frames: 0), at: 0)
        surface.look(.facts(comingBack: true, frames: 0, answeredAt: 1), at: 1)
        surface.look(.facts(comingBack: true, frames: 0, answeredAt: 1), at: 5.1)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(.facts(comingBack: true, frames: 0, stalled: true, answeredAt: 1), at: 8)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(.facts(comingBack: true, frames: 1, answeredAt: 9), at: 9)
        surface.look(.facts(comingBack: true, frames: 1, answeredAt: 9), at: 9.3)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("the return from the background is over once the session is ready or nothing is coming back")
    func theReturnEnds() {
        #expect(SessionCoverScript.Facts.facts(returning: true).facts.returnHasEnded)
        #expect(!SessionCoverScript.Facts.facts(.disconnected, putBack: true, returning: true).facts.returnHasEnded)
        #expect(!SessionCoverScript.Facts.facts(.idle, dialling: true, returning: true).facts.returnHasEnded)
        #expect(SessionCoverScript.Facts.facts(dropped, returning: true).facts.returnHasEnded)
    }
}
