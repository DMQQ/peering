import Testing

@testable import RemoteCore

/// The figures are from a phone log of 2026-12-27, where the LAN's 1.5 s was applied to a tailnet path on cellular.
@Suite("Judging a silence against the path it is on")
struct CarryOverPathEvidenceTests {
    private typealias Evidence = CarryOverPolicy.PathEvidence

    @Test("a path with a LAN's round trip keeps the LAN's 1.5 s, a slower one gets the second between pings and four round trips, none more than 4 s")
    func theSilenceAllowedGrowsWithTheRoundTrip() {
        #expect(CarryOverPolicy.silenceBeforeCarrying(roundTrip: nil) == 1.5)
        #expect(CarryOverPolicy.silenceBeforeCarrying(roundTrip: 0.005) == 1.5)
        #expect(CarryOverPolicy.silenceBeforeCarrying(roundTrip: 0.125) == 1.5)
        #expect(abs(CarryOverPolicy.silenceBeforeCarrying(roundTrip: 0.42) - 2.68) < 0.001)
        #expect(CarryOverPolicy.silenceBeforeCarrying(roundTrip: 3.5) == 4)
    }

    @Test("a path that delivers nothing is gone as soon as its silence is up, grace or not")
    func aPathThatDeliversNothingIsGone() {
        #expect(CarryOverPolicy.carryReason(silentFor: 1.8, evidence: Evidence(transportQuietFor: 1.8, roundTrip: 0.06, settledFor: 19)) == .gone)
        #expect(CarryOverPolicy.carryReason(silentFor: 1.6, evidence: Evidence(transportQuietFor: 1.6, roundTrip: 0.01, settledFor: 1.6)) == .gone)
        #expect(CarryOverPolicy.carryReason(silentFor: 1.4, evidence: Evidence(transportQuietFor: 1.4, roundTrip: 0.01, settledFor: 30)) == nil)
    }

    @Test("a session judged by its pongs alone carries as before")
    func withoutATransportReadingTheSilenceDecides() {
        #expect(CarryOverPolicy.carryReason(silentFor: 1.6, evidence: Evidence()) == .gone)
        #expect(CarryOverPolicy.carryReason(silentFor: 1.1, evidence: Evidence()) == nil)
        #expect(CarryOverPolicy.carryReason(silentFor: nil, evidence: Evidence()) == nil)
    }

    /// 18:19:12: carried 1.5 s after it connected, before its first pong, with a packet arriving about every second.
    @Test func aPathStillDeliveringPacketsIsNotLeftInItsFirstSeconds() {
        let evidence = Evidence(transportQuietFor: 1.07, roundTrip: 0.084, settledFor: 1.5)
        #expect(CarryOverPolicy.carryReason(silentFor: 1.5, evidence: evidence) == nil)
        #expect(!CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: 1.5, now: 100, evidence: evidence))
        #expect(CarryOverPolicy.carryReason(silentFor: 4.5, evidence: Evidence(transportQuietFor: 0.9, roundTrip: 0.084, settledFor: 4.5)) == nil)
        // Five seconds without one answer is a path worth leaving, a second before the session would give up on it.
        #expect(CarryOverPolicy.carryReason(silentFor: 5, evidence: Evidence(transportQuietFor: 0.9, roundTrip: 0.084, settledFor: 5)) == .slow)
    }

    /// 18:11:22: ten seconds in, pongs 1.7 s late on a path whose answers took 220 ms and whose last packet was a quarter second old.
    @Test func aSlowPathIsKeptUntilTheLongestWaitAnyPathGets() {
        #expect(CarryOverPolicy.carryReason(silentFor: 1.7, evidence: Evidence(transportQuietFor: 0.26, roundTrip: 0.219, settledFor: 10)) == nil)
        #expect(CarryOverPolicy.carryReason(silentFor: 3.9, evidence: Evidence(transportQuietFor: 0.26, roundTrip: 0.219, settledFor: 12)) == nil)
        #expect(CarryOverPolicy.carryReason(silentFor: 4, evidence: Evidence(transportQuietFor: 0.26, roundTrip: 0.219, settledFor: 12)) == .slow)
        #expect(CarryOverPolicy.shouldCarry(canCarry: true, moveStartedAt: nil, silentFor: 4, now: 100, evidence: Evidence(transportQuietFor: 0.26, roundTrip: 0.219, settledFor: 12)))
    }

    @Test("a network change on a slow path waits the session's own grace for its round trip, on a LAN the half second it always did")
    func theAnswerAfterANetworkChangeGrowsWithTheRoundTrip() {
        #expect(CarryOverPolicy.answerAfterNetworkChange(roundTripMilliseconds: nil) == 0.5)
        #expect(CarryOverPolicy.answerAfterNetworkChange(roundTripMilliseconds: 4) == 0.5)
        #expect(CarryOverPolicy.answerAfterNetworkChange(roundTripMilliseconds: 200) == 1)
        #expect(CarryOverPolicy.answerAfterNetworkChange(roundTripMilliseconds: 420) == 1.5)
    }
}
