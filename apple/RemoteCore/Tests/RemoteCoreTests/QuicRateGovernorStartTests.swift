import Testing

@testable import RemoteCore

@Suite("The picture's bitrate while a new link is still showing what it carries")
struct QuicRateGovernorStartTests {
    /// The capacity estimate follows the delivered rate, as it did in the log these figures come from.
    private func reading(_ roundTripMilliseconds: Int, delivered kbps: UInt64, backlog: Int = 0) -> QuicRateGovernor.Reading {
        .init(
            ceilingKbps: 20_000, backlogBytes: backlog,
            deliveryRateBytesPerSecond: kbps * 125, bandwidthBytesPerSecond: kbps * 125,
            roundTrip: .milliseconds(roundTripMilliseconds), minimumRoundTrip: .milliseconds(55)
        )
    }

    /// A relayed session's first readings, half a second apart: its keyframes swelled the round trip while the link delivered more and more.
    private var relayedStart: [QuicRateGovernor.Reading] {
        [
            reading(160, delivered: 889, backlog: 109_516), reading(117, delivered: 4_200, backlog: 109_665),
            reading(240, delivered: 4_200), reading(244, delivered: 4_568), reading(200, delivered: 4_568),
            reading(184, delivered: 5_286), reading(181, delivered: 5_736, backlog: 101_446), reading(190, delivered: 5_736),
            reading(201, delivered: 7_029), reading(150, delivered: 7_029),
        ]
    }

    @Test("keyframes queueing on a link that keeps delivering more do not send the picture to the floor")
    func aRisingDeliveryLimitsTheCuts() {
        var governor = QuicRateGovernor(startingKbps: 3_000)
        var lowest = Int.max
        for step in relayedStart {
            _ = governor.decide(step)
            lowest = min(lowest, governor.targetKbps)
        }
        #expect(lowest >= 2_500)
    }

    @Test("a link that is queueing before it has shown any speed is not sent more")
    func aSwollenStartIsNotClimbed() {
        var governor = QuicRateGovernor(startingKbps: 3_000)
        for _ in 0..<QuicRateGovernor.warmUpDecisions { _ = governor.decide(reading(160, delivered: 0)) }
        #expect(governor.targetKbps == 3_000)
    }

    @Test("once that queue has drained the picture goes to what the link has shown, not back up in small steps")
    func theDrainedLinkIsUsedAtOnce() {
        var governor = QuicRateGovernor(startingKbps: 3_000)
        for step in relayedStart { _ = governor.decide(step) }
        for _ in 0..<(QuicRateGovernor.holdDecisions + 1) { _ = governor.decide(reading(70, delivered: 8_857)) }
        #expect(governor.targetKbps >= 5_000)
    }

    @Test("a link that got worse after showing more is still cut all the way down")
    func aStandingPeakStopsCounting() {
        var governor = QuicRateGovernor(startingKbps: 3_000)
        for step in relayedStart { _ = governor.decide(step) }
        for _ in 0..<30 { _ = governor.decide(reading(600, delivered: 7_029, backlog: 300_000)) }
        #expect(governor.targetKbps <= 600)
    }
}
