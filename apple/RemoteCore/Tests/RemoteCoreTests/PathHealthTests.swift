import Testing

@testable import RemoteCore

@Suite("Path health")
struct PathHealthTests {
    private func health(roundTripMilliseconds: Int, lostBytes: UInt64 = 0, sentBytes: UInt64 = 0, backlog: Int = 0, route: String = "direct") throws -> PathHealth {
        let peer = try #require(QuicAddress(host: "192.0.2.1", port: 4433))
        let sample = QuicConnection.PathSample(
            roundTrip: .milliseconds(roundTripMilliseconds), minimumRoundTrip: .milliseconds(10), congestionWindowBytes: 14_000,
            deliveryRateBytesPerSecond: 0, bandwidthBytesPerSecond: 0, lostBytes: lostBytes, sentBytes: sentBytes, peer: peer
        )
        return PathHealth(route: route, sample: sample, backlogBytes: backlog, hearsRelay: true, hearsElsewhere: true)
    }

    @Test("a round trip that jitters and counters that only grow are the same state, so a steady path says one heartbeat a minute")
    func jitterAndTrafficAreNotNews() throws {
        var gate = LogChangeGate<PathHealth>(repeatingAfter: .seconds(60))
        let start = ContinuousClock.now
        let first = gate.passes(try health(roundTripMilliseconds: 12, sentBytes: 10_000), at: start)
        let second = gate.passes(try health(roundTripMilliseconds: 31, sentBytes: 900_000), at: start + .seconds(5))
        #expect(first)
        #expect(!second)
    }

    @Test func lossABacklogASlowRoundTripAndAnotherPathAreEachNews() throws {
        let steady = try health(roundTripMilliseconds: 12)
        #expect(try health(roundTripMilliseconds: 12, lostBytes: 4096) != steady)
        #expect(try health(roundTripMilliseconds: 12, backlog: 1200) != steady)
        #expect(try health(roundTripMilliseconds: 71) != steady)
        #expect(try health(roundTripMilliseconds: 12, route: "relay") != steady)
    }

    @Test func slowIsTwiceTheBestRoundTripAndFiftyMillisecondsMore() {
        #expect(!PathHealth.isSlow(roundTrip: .milliseconds(70), floor: .milliseconds(10)))
        #expect(PathHealth.isSlow(roundTrip: .milliseconds(71), floor: .milliseconds(10)))
    }
}
