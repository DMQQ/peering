import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The cover over a session stays until its connection has drawn a picture of its own")
struct SessionCoverFirstPictureTests {
    private let dropped = SessionCoverScript.dropped
    private let before = ObjectIdentifier(Int.self)
    private let after = ObjectIdentifier(String.self)
    private let third = ObjectIdentifier(Bool.self)

    @Test("a redial whose Mac answers but is slow to send its screen stays on the reconnecting screen, however long that takes")
    func aSlowFirstPictureKeepsTheCover() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0, connection: before), at: 1)
        surface.look(.facts(dropped, putBack: true, attempt: 1, connection: before), at: 2)
        surface.look(.facts(comingBack: true, answeredAt: 3, connection: after, described: false), at: 3)
        for seconds in [3.4, 8, 20, 44] {
            let recheck = surface.look(.facts(comingBack: true, answeredAt: seconds, connection: after, described: false), at: seconds)
            #expect(surface.cover.screen == .reconnecting)
            #expect(surface.cover.reconnect?.stage == .redialling(attempt: 1, overRelay: nil))
            #expect(recheck == nil)
        }
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 44, connection: after), at: 44.5)
        #expect(surface.cover.screen == nil)
        #expect(surface.screensSeen == [.reconnecting])
    }

    @Test("a picture drawn by an earlier dial of the same reconnect does not uncover the dial after it")
    func anEarlierDialsPictureDoesNotCount() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0, connection: before), at: 1)
        surface.look(.facts(dropped, putBack: true, attempt: 1, connection: before), at: 2)
        surface.look(.facts(comingBack: true, answeredAt: 3, connection: after, described: false), at: 3)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 3, connection: after), at: 3.05)
        surface.look(.facts(dropped, putBack: true, frames: 6, attempt: 1, connection: after), at: 3.1)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 4, connection: third, described: false), at: 4)
        surface.look(.facts(comingBack: true, frames: 6, answeredAt: 9, connection: third, described: false), at: 9)
        #expect(surface.cover.screen == .reconnecting)
        #expect(surface.cover.reconnect?.pictureIsBack == false)
        surface.look(.facts(comingBack: true, frames: 7, answeredAt: 9, connection: third), at: 9.5)
        #expect(surface.cover.screen == nil)
    }

    @Test("a redial that arrives ready on a new connection without the phase ever leaving ready still waits for its own picture")
    func aQuietRedialWaitsForItsOwnPicture() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0, connection: before), at: 1)
        surface.look(.facts(stalled: true, answeredAt: 0, connection: before), at: 3)
        surface.look(.facts(answeredAt: 4, connection: after, described: false), at: 4)
        surface.look(.facts(answeredAt: 4, connection: after, described: false), at: 9)
        #expect(surface.cover.screen == .reconnecting)
        surface.look(.facts(frames: 6, answeredAt: 9, connection: after), at: 9.4)
        #expect(surface.cover.screen == nil)
    }

    @Test("a stall on a connection that has its picture is still let go after the picture wait, since a still screen sends nothing")
    func aStillScreenOnTheSameConnectionIsLetGo() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0, connection: before), at: 1)
        surface.look(.facts(stalled: true, answeredAt: 0, connection: before), at: 3)
        surface.look(.facts(answeredAt: 4, connection: before), at: 4)
        surface.look(.facts(answeredAt: 4, connection: before), at: 8.1)
        #expect(surface.cover.screen == nil)
    }

    @Test("a stall that interrupts the wait for a redial's picture goes back to the redial's last step once the Mac answers")
    func aStallBeforeTheFirstPictureReturnsToTheRedial() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0, connection: before), at: 1)
        surface.look(.facts(dropped, putBack: true, attempt: 1, connection: before), at: 2)
        surface.look(.facts(comingBack: true, answeredAt: 3, connection: after, described: false), at: 3)
        surface.look(.facts(comingBack: true, stalled: true, answeredAt: 3, connection: after, described: false), at: 6)
        #expect(surface.cover.reconnect?.stage == .waitingForMac)
        surface.look(.facts(comingBack: true, answeredAt: 7, connection: after, described: false), at: 7)
        surface.look(.facts(comingBack: true, answeredAt: 7, connection: after, described: false), at: 7.4)
        #expect(surface.cover.reconnect?.stage == .redialling(attempt: 0, overRelay: nil))
    }

    @Test("a mode that keeps the session without its picture is not held for one")
    func aModeWithNoPictureIsNotHeld() {
        var surface = SessionCoverScript()
        surface.look(.facts(answeredAt: 0, connection: before), at: 1)
        surface.look(.facts(dropped, putBack: true, attempt: 1, connection: before, showsPicture: false), at: 2)
        surface.look(.facts(comingBack: true, answeredAt: 3, connection: after, described: false, showsPicture: false), at: 3)
        surface.look(.facts(comingBack: true, answeredAt: 3, connection: after, described: false, showsPicture: false), at: 7.1)
        #expect(surface.cover.screen == nil)
    }

    @Test("a screen built over a session already under way lets a stall go as any other, and is not held for a picture it never saw arrive")
    func aScreenBuiltOverALiveSessionIsNotHeld() {
        var surface = SessionCoverScript()
        surface.look(.facts(frames: 3, stalled: true, answeredAt: 0, connection: before), at: 1)
        surface.look(.facts(frames: 3, answeredAt: 2, connection: before), at: 2)
        surface.look(.facts(frames: 3, answeredAt: 2, connection: before), at: 6.1)
        #expect(surface.cover.screen == nil)
    }
}
