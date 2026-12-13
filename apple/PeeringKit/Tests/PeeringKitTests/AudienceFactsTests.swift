import Foundation
import RemoteCore
import Testing
@testable import PeeringKit

struct AudienceFactsTests {
    private final class Connection {}

    @Test func nobodyServedCountsNoViewers() {
        let audience = VideoAudience<Connection>()
        #expect(HostVideoEvent.AudienceFacts(audience) == HostVideoEvent.AudienceFacts(viewers: 0, paused: 0))
    }

    @Test func aConnectionWaitingForItsDescriptionCountsAsTheViewer() {
        var audience = VideoAudience<Connection>()
        audience.connected(Connection(), described: false)
        #expect(HostVideoEvent.AudienceFacts(audience).viewers == 1)
    }

    @Test func aSecondConnectionReplacesTheFirstRatherThanAddingAViewer() {
        var audience = VideoAudience<Connection>()
        audience.connected(Connection(), described: true)
        audience.connected(Connection(), described: true)
        #expect(HostVideoEvent.AudienceFacts(audience).viewers == 1)
    }

    @Test func aPausedConnectionIsCountedApartFromTheViewers() {
        var audience = VideoAudience<Connection>()
        let phone = Connection()
        audience.connected(phone, described: true)
        _ = audience.pause(phone)
        #expect(HostVideoEvent.AudienceFacts(audience) == HostVideoEvent.AudienceFacts(viewers: 0, paused: 1))
    }
}
