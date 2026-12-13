import Foundation
import Testing

@testable import RemoteCore

/// A class, because the audience compares identity.
private final class Connection {
    let leg: String

    init(_ leg: String) { self.leg = leg }
}

/// A connection that arrives while the stream has no description waits beside the served one, which keeps the picture until the newcomer can take it.
@Suite("The video audience's hand-over")
struct VideoAudienceHandOverTests {
    @Test("the served connection keeps the picture while a newer one waits for a description")
    func servedConnectionKeepsThePictureWhileAnotherWaits() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)

        audience.connected(relay, described: false)

        #expect(audience.served === lan)
        #expect(!audience.isIdle)
    }

    @Test("closing the served connection mid hand-over leaves the waiting one owed the picture")
    func closingTheServedConnectionLeavesTheWaitingOne() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)
        audience.connected(relay, described: false)
        let generation = audience.generation

        #expect(audience.closed(lan) == .attached)
        #expect(audience.generation > generation)
        #expect(audience.served === relay)
        #expect(audience.described() === relay)
        #expect(audience.standbyConnections.isEmpty, "a closed connection is not handed the picture back")
    }

    @Test("closing the waiting connection mid hand-over leaves the served one alone")
    func closingTheWaitingConnectionLeavesTheServedOne() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)
        audience.connected(relay, described: false)

        #expect(audience.closed(relay) == .waiting)
        #expect(audience.served === lan)
        #expect(audience.described() == nil, "nothing is waiting any more")
        #expect(audience.standbyConnections.isEmpty, "the served connection was never replaced")
    }

    @Test("pausing the served connection mid hand-over keeps the capture for the waiting one")
    func pausingTheServedConnectionKeepsTheWaitingOne() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        audience.connected(lan, described: true)
        audience.connected(relay, described: false)

        #expect(audience.pause(lan) == .attached)
        #expect(!audience.isIdle)
        #expect(audience.served === relay)
        #expect(audience.pausedConnections.map(\.leg) == ["lan"])
    }

    @Test("a second waiting connection replaces the first without taking the picture from the served one")
    func aNewerWaitingConnectionRetiresTheOlderOne() {
        var audience = VideoAudience<Connection>()
        let lan = Connection("lan")
        let relay = Connection("relay")
        let retry = Connection("retry")
        audience.connected(lan, described: true)
        audience.connected(relay, described: false)

        audience.connected(retry, described: false)

        #expect(audience.served === lan)
        #expect(audience.standbyConnections.map(\.leg) == ["relay"])
        #expect(audience.described() === retry)
        #expect(audience.standbyConnections.map(\.leg) == ["relay", "lan"])
    }

    /// The streamer is still sending to it, so a pause reporting anything but attached would leave frames flowing to a client that asked for none.
    @Test("a served connection that asks again before a description still pauses as attached")
    func servedConnectionAskingAgainStillPausesAsAttached() {
        var audience = VideoAudience<Connection>()
        let phone = Connection("phone")
        audience.connected(phone, described: true)
        audience.connected(phone, described: false)

        #expect(audience.served === phone)
        #expect(audience.pause(phone) == .attached)
        #expect(audience.isIdle)
        #expect(audience.standbyConnections.isEmpty, "a connection is never on standby behind itself")
    }

    @Test("a served connection that asks again is described back into its own seat")
    func servedConnectionAskingAgainIsDescribedAgain() {
        var audience = VideoAudience<Connection>()
        let phone = Connection("phone")
        audience.connected(phone, described: true)
        audience.connected(phone, described: false)

        #expect(audience.described() === phone, "so the streamer attaches it with the new description")
        #expect(audience.served === phone)
        #expect(audience.described() == nil)
        #expect(audience.standbyConnections.isEmpty)
    }
}
