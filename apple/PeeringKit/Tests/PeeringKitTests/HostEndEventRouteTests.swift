import RemoteCore
import Testing

@testable import PeeringKit

struct HostEndEventRouteTests {
    private func properties(route: HostEventCodes.Route, nat: NATMapping?, direct: HostEventCodes.DirectPathFacts? = nil) -> [String: any Sendable] {
        HostEventCodes.endProperties(
            reason: .clientClosed, durationSeconds: 5, route: route, clientPlatform: nil,
            bytesSent: 0, droppedFrames: 0, encoderRestarts: 0, sessionRef: nil, directPath: direct, nat: nat
        )
    }

    @Test func aSessionOffTheLocalNetworkReportsHowTheHostsNATMapsPorts() {
        let found = properties(route: .relay, nat: .hard(portDelta: 4_000))
        #expect(found["nat_mapping"] as? String == "hard")
        #expect(found["nat_port_delta"] as? Int == 1_000)
    }

    @Test func aSessionOnTheLocalNetworkReportsNoNATFacts() {
        let found = properties(route: .lan, nat: .easy)
        #expect(found["nat_mapping"] == nil)
    }

    @Test func aSessionWithNoNATReadingReportsNone() {
        #expect(properties(route: .relay, nat: nil)["nat_mapping"] == nil)
    }

    @Test func theDirectPathAttemptIsReportedOnlyOffTheLocalNetwork() {
        let facts = HostEventCodes.DirectPathFacts(outcome: .notTried, portMapping: .refused)
        let relayed = properties(route: .relay, nat: nil, direct: facts)
        #expect(relayed["port_mapping"] as? String == "refused")
        #expect(relayed["direct_outcome"] as? String == ClientSession.DirectPath.notTried.outcomeName)
        #expect(properties(route: .lan, nat: nil, direct: facts)["port_mapping"] == nil)
    }
}
