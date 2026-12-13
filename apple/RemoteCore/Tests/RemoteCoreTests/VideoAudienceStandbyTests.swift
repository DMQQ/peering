import Foundation
import Testing

@testable import RemoteCore

/// A class, because the audience compares identity.
private final class Connection {
    let leg: String

    init(_ leg: String) { self.leg = leg }
}

/// A phone that dials LAN and relay at once can have both legs reach the Mac. The leg it keeps may be the one that arrived first, and before standby existed it was left with no picture once the other closed.
@Suite("The video audience's standby")
struct VideoAudienceStandbyTests {
    @Test("a connection a newer one replaced gets the seat back when the newer one closes")
    func replacedConnectionIsHandedTheSeatBack() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)
        audience.connected(relay, described: true)

        audience.closed(relay)

        #expect(audience.nextStandby() === lan)
    }

    @Test("a replaced connection that closes first is forgotten, not handed the seat")
    func closedStandbyIsForgotten() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)
        audience.connected(relay, described: true)

        #expect(audience.closed(lan) == .unrelated)
        audience.closed(relay)

        #expect(audience.nextStandby() == nil)
    }

    @Test("closing a standby connection does not touch the served one or reschedule anything")
    func closingStandbyLeavesTheServedConnectionAlone() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)
        audience.connected(relay, described: true)
        let generation = audience.generation

        audience.closed(lan)

        #expect(audience.served === relay)
        #expect(audience.generation == generation)
    }

    @Test("nothing is handed over while a connection is still served")
    func noHandOverWhileServed() {
        var audience = VideoAudience<Connection>()
        audience.connected(Connection("lan"), described: true)
        audience.connected(Connection("relay"), described: true)

        #expect(audience.nextStandby() == nil)
    }

    @Test("closing the only connection leaves nothing to hand over")
    func nothingToHandOverAlone() {
        var audience = VideoAudience<Connection>()
        let phone = Connection("phone")
        audience.connected(phone, described: true)

        audience.closed(phone)

        #expect(audience.nextStandby() == nil)
        #expect(audience.isIdle)
    }

    @Test("the newest replaced connection is handed over first")
    func newestStandbyFirst() {
        var audience = VideoAudience<Connection>()
        let oldest = Connection("oldest")
        let newer = Connection("newer")
        let served = Connection("served")
        audience.connected(oldest, described: true)
        audience.connected(newer, described: true)
        audience.connected(served, described: true)

        audience.closed(served)

        #expect(audience.nextStandby() === newer)
        #expect(audience.standbyConnections.map(\.leg) == ["oldest"])
    }

    @Test("a connection that paused is not handed the picture later")
    func pausedStandbyIsNotHandedOver() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)
        audience.connected(relay, described: true)

        #expect(audience.pause(lan) == .unrelated)
        audience.closed(relay)

        #expect(audience.nextStandby() == nil)
    }

    @Test("a waiting connection replaces the served one only once it is described")
    func waitingConnectionRetiresTheServedOneWhenDescribed() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)
        audience.connected(relay, described: false)

        #expect(audience.standbyConnections.isEmpty, "the served connection keeps the picture until the new one can take it")
        _ = audience.described()

        #expect(audience.served === relay)
        #expect(audience.standbyConnections.map(\.leg) == ["lan"])
    }

    @Test("a standby connection that connects again takes the seat without staying on standby")
    func reconnectingStandbyLeavesStandby() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)
        audience.connected(relay, described: true)

        audience.connected(lan, described: true)

        #expect(audience.served === lan)
        #expect(audience.standbyConnections.map(\.leg) == ["relay"])
    }

    @Test("standby keeps only the newest connections up to its limit")
    func standbyIsLimited() {
        var audience = VideoAudience<Connection>()
        let legs = (0...VideoAudience<Connection>.standbyLimit + 1).map { Connection("leg \($0)") }
        for leg in legs { audience.connected(leg, described: true) }

        #expect(audience.standbyConnections.count == VideoAudience<Connection>.standbyLimit)
        #expect(audience.standbyConnections.first === legs[1], "the oldest was forgotten")
    }

    @Test("a paused client's other connections can be let go of, and only theirs")
    func droppingStandbyByClient() {
        var audience = VideoAudience<Connection>()
        let otherPhone = Connection("other phone")
        let oldLeg = Connection("phone old leg")
        let liveLeg = Connection("phone live leg")
        audience.connected(otherPhone, described: true)
        audience.connected(oldLeg, described: true)
        audience.connected(liveLeg, described: true)

        let dropped = audience.dropStandby { $0.leg.hasPrefix("phone") }

        #expect(dropped.map(\.leg) == ["phone old leg"])
        #expect(audience.standbyConnections.map(\.leg) == ["other phone"])
    }

    @Test("emptying the audience forgets standby too")
    func removeAllForgetsStandby() {
        var audience = VideoAudience<Connection>()
        audience.connected(Connection("lan"), described: true)
        audience.connected(Connection("relay"), described: true)

        audience.removeAll()

        #expect(audience.standbyConnections.isEmpty)
        #expect(audience.nextStandby() == nil)
    }
}
