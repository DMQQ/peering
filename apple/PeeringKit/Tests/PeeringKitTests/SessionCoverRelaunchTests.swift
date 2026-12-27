import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Which screen covers a session put back by a relaunch")
struct SessionCoverRelaunchTests {
    private let dropped = SessionCoverScript.dropped

    @Test("a relaunch putting the last Mac back is on the reconnecting screen at once, with no lost link in its steps")
    func aRelaunchIsOnTheReconnectingScreenAtOnce() {
        var surface = SessionCoverScript()
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, frames: 0), at: 0)
        #expect(surface.cover.screen == .reconnecting)
        #expect(surface.cover.reconnect?.showsAtOnce == true)
        #expect(surface.cover.reconnect?.origin == .reopened)
        surface.look(.facts(.handshaking, putBack: true, comingBack: true, frames: 0), at: 0.4)
        surface.look(.facts(comingBack: true, frames: 0), at: 0.6)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(.facts(comingBack: true, frames: 1, answeredAt: 1), at: 1)
        surface.look(.facts(comingBack: true, frames: 1, answeredAt: 1), at: 1.3)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a relaunch whose first attempt fails stays on the reconnecting screen through the retry")
    func aRelaunchThatFailsOnceStaysOnOneScreen() {
        var surface = SessionCoverScript()
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, frames: 0), at: 0)
        surface.look(.facts(dropped, putBack: true, comingBack: true, frames: 0, attempt: 1), at: 8)
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, frames: 0, attempt: 1), at: 9)
        surface.look(.facts(.handshaking, putBack: true, comingBack: true, frames: 0, attempt: 1), at: 9.3)
        surface.look(.facts(comingBack: true, frames: 0), at: 9.5)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(.facts(comingBack: true, frames: 1, answeredAt: 10), at: 10)
        surface.look(.facts(comingBack: true, frames: 1, answeredAt: 10), at: 10.3)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a relaunch first seen once it is ready still waits for its picture on the reconnecting screen")
    func aRelaunchSeenAtReadyWaitsOnTheReconnectingScreen() {
        var surface = SessionCoverScript()
        surface.look(.facts(comingBack: true, frames: 0, overRelay: false), at: 0)
        #expect(surface.cover.reconnect?.stage == .redialling(attempt: 0, overRelay: false))
        #expect(surface.cover.reconnect?.origin == .reopened)
        #expect(surface.cover.reconnect?.showsAtOnce == true)
        surface.look(.facts(comingBack: true, frames: 0, overRelay: false, answeredAt: 0.5), at: 0.5)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(.facts(comingBack: true, frames: 1, overRelay: false, answeredAt: 0.5), at: 0.9)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("under the relaunch cover the session is on the reconnecting screen, and the cover tells the finish once the picture is there")
    func underTheRelaunchCoverTheCoverOwnsTheFinish() {
        var surface = SessionCoverScript()
        surface.look(.facts(comingBack: true, underRelaunch: true, frames: 0), at: 0)
        #expect(surface.cover.screen == .reconnecting)
        #expect(surface.cover.reconnect?.origin == .reopened)
        #expect(surface.cover.reconnect?.showsAtOnce == true)
        #expect(surface.cover.reconnect?.finishIsToldByCover == true)
        surface.look(.facts(comingBack: true, underRelaunch: true, frames: 1), at: 0.4)
        #expect(surface.cover.screen == nil)
        surface.look(.facts(comingBack: true, frames: 1, answeredAt: 1), at: 1.6)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a relaunch cover that gives up on the picture leaves the same reconnecting screen under it, which then tells its own finish")
    func aRelaunchCoverThatGivesUpLeavesTheSameScreen() {
        var surface = SessionCoverScript()
        surface.look(.facts(comingBack: true, underRelaunch: true, frames: 0, overRelay: true), at: 0)
        let underCover = surface.cover.reconnect
        surface.look(.facts(comingBack: true, frames: 0, overRelay: true), at: 3)
        #expect(surface.cover.reconnect?.stage == underCover?.stage)
        #expect(surface.cover.reconnect?.origin == underCover?.origin)
        #expect(surface.cover.reconnect?.finishIsToldByCover == false)
        surface.look(.facts(comingBack: true, frames: 1, overRelay: true, answeredAt: 3.5), at: 3.5)
        surface.look(.facts(comingBack: true, frames: 1, overRelay: true, answeredAt: 3.5), at: 3.8)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a relaunch that fails once under its cover is one reconnecting screen through the retry")
    func aRelaunchThatFailsUnderItsCoverStaysOnOneScreen() {
        var surface = SessionCoverScript()
        surface.look(.facts(.connecting, dialling: true, putBack: true, comingBack: true, underRelaunch: true, frames: 0), at: 0)
        surface.look(.facts(dropped, putBack: true, comingBack: true, underRelaunch: true, frames: 0, attempt: 1), at: 8)
        surface.look(.facts(.handshaking, putBack: true, comingBack: true, underRelaunch: true, frames: 0, attempt: 1), at: 9.3)
        surface.look(.facts(comingBack: true, underRelaunch: true, frames: 0), at: 9.5)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(.facts(comingBack: true, underRelaunch: true, frames: 1), at: 9.9)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a relaunch whose cover left at its cap arrives on the reconnecting screen, never the connecting sequence")
    func aRelaunchAfterTheCapArrivesReconnecting() {
        var surface = SessionCoverScript()
        surface.look(.facts(comingBack: true, frames: 0), at: 14)
        #expect(surface.cover.screen == .reconnecting)
        #expect(surface.cover.reconnect?.finishIsToldByCover == false)
        surface.look(.facts(comingBack: true, frames: 1, answeredAt: 14.5), at: 14.5)
        surface.look(.facts(comingBack: true, frames: 1, answeredAt: 14.5), at: 14.8)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a relaunch into a mode that draws no picture has nothing to wait for under its cover")
    func aRelaunchThatDrawsNoPictureRaisesNothing() {
        var surface = SessionCoverScript()
        surface.look(.facts(comingBack: true, underRelaunch: true, frames: 0, noPicture: true), at: 0)
        #expect(surface.cover.screen == nil)
        surface.look(.facts(comingBack: true, frames: 0, noPicture: true, answeredAt: 1), at: 2)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen.isEmpty)
    }
}
