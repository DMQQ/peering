import Testing

@testable import RemoteCore

struct QuicRateGovernorTests {
    private func reading(ceiling: Int = 30_000, backlog: Int = 0, delivered: UInt64 = 0, bandwidth: UInt64 = 0) -> QuicRateGovernor.Reading {
        .init(ceilingKbps: ceiling, backlogBytes: backlog, deliveryRateBytesPerSecond: delivered, bandwidthBytesPerSecond: bandwidth)
    }

    private func warmedUp(_ startingKbps: Int, ceiling: Int = 30_000) -> QuicRateGovernor {
        var governor = QuicRateGovernor(startingKbps: startingKbps)
        for _ in 0..<3 { _ = governor.decide(reading(ceiling: ceiling)) }
        return governor
    }

    @Test("the first keyframe's backlog is not read as congestion")
    func theStartIsNotCongestion() {
        var governor = QuicRateGovernor(startingKbps: 3_000)
        _ = governor.decide(reading(backlog: 400_000, delivered: 250_000, bandwidth: 250_000))
        #expect(governor.targetKbps == 3_000)
    }

    @Test("a path not yet measured is not climbed blindly during the warm-up")
    func theWarmUpHoldsWithoutAMeasurement() {
        var governor = QuicRateGovernor(startingKbps: 3_000)
        for _ in 0..<3 { _ = governor.decide(reading()) }
        #expect(governor.targetKbps == 3_000)
    }

    @Test("a clear path is used up to the capacity estimate at once, not climbed to slowly")
    func aClearPathJumpsToTheEstimate() {
        var governor = QuicRateGovernor(startingKbps: 2_000)
        // 2.5 MB/s estimated is 20 Mbit/s; 60 % of it is 12 Mbit/s.
        _ = governor.decide(reading(ceiling: 30_000, bandwidth: 2_500_000))
        #expect(governor.targetKbps == 12_000)
    }

    @Test("a queue drops the bitrate at once to below what the link delivered")
    func aQueueBacksOffBelowTheDeliveredRate() {
        var governor = QuicRateGovernor(startingKbps: 30_000)
        for _ in 0..<3 { _ = governor.decide(reading(ceiling: 30_000)) }
        // 1.25 MB/s delivered is 10 Mbit/s; a 400 KB backlog is far past 40 ms of it.
        let changed = governor.decide(reading(backlog: 400_000, delivered: 1_250_000, bandwidth: 1_250_000))
        #expect(changed == 7_000)
        #expect(governor.targetKbps == 7_000)
    }

    @Test("with no queue the bitrate climbs gradually and stops at the user's ceiling")
    func climbsToTheCeiling() {
        var governor = warmedUp(5_000, ceiling: 8_000)
        _ = governor.decide(reading(ceiling: 8_000))
        #expect(governor.targetKbps == 5_500)
        for _ in 0..<20 { _ = governor.decide(reading(ceiling: 8_000)) }
        #expect(governor.targetKbps == 8_000)
    }

    @Test("a backlog within the tolerated sending time is not a queue")
    func aSmallBacklogIsTolerated() {
        var governor = warmedUp(20_000)
        // 40 ms of 10 MB/s is 400 KB.
        _ = governor.decide(reading(backlog: 300_000, delivered: 10_000_000, bandwidth: 10_000_000))
        #expect(governor.targetKbps > 20_000)
    }

    @Test("the bitrate never goes below the floor, even when nothing was measured")
    func neverBelowTheFloor() {
        var governor = warmedUp(1_200, ceiling: 1_200)
        for _ in 0..<10 { _ = governor.decide(reading(backlog: 1_000_000)) }
        #expect(governor.targetKbps == QuicRateGovernor.floorKbps)
    }

    @Test("lowering the ceiling takes effect on the next decision")
    func aLowerCeilingAppliesAtOnce() {
        var governor = QuicRateGovernor(startingKbps: 30_000)
        #expect(governor.decide(reading(ceiling: 6_000)) == 6_000)
    }

    @Test("a change too small to matter is not reported")
    func smallStepsAreNotReported() {
        var governor = warmedUp(7_900, ceiling: 7_900)
        #expect(governor.decide(reading(ceiling: 8_000)) == nil)
        #expect(governor.targetKbps == 8_000)
    }

    @Test("a round trip swelling far past the path's minimum backs off though the Mac's own queue is empty, by how far it swelled")
    func aFillingNetworkBufferBacksOff() {
        var governor = warmedUp(8_000)
        let swelling = QuicRateGovernor.Reading(
            ceilingKbps: 30_000, backlogBytes: 0, deliveryRateBytesPerSecond: 1_000_000, bandwidthBytesPerSecond: 4_000_000,
            roundTrip: .milliseconds(400), minimumRoundTrip: .milliseconds(135)
        )
        #expect(governor.decide(swelling) == nil, "one swollen round trip holds rather than cuts")
        let changed = governor.decide(swelling)
        // 135 / 400 is below the deepest cut, so half; the delivered rate alone (5 600) would have cut less.
        #expect(changed == 4_000)
    }

    @Test("a keyframe's single swollen round trip holds the rate instead of halving it")
    func aSingleSpikeIsNotACut() {
        var governor = warmedUp(8_000)
        _ = governor.decide(swollen(400))
        #expect(governor.targetKbps == 8_000)
        _ = governor.decide(swollen(60))
        #expect(governor.targetKbps > 8_000)
    }

    @Test("an ordinary wobble in the round trip keeps climbing")
    func aSmallWobbleIsNotAQueue() {
        var governor = warmedUp(8_000)
        _ = governor.decide(.init(
            ceilingKbps: 30_000, backlogBytes: 0, deliveryRateBytesPerSecond: 1_000_000, bandwidthBytesPerSecond: 0,
            roundTrip: .milliseconds(180), minimumRoundTrip: .milliseconds(135)
        ))
        #expect(governor.targetKbps > 8_000)
    }

    private func swollen(_ roundTripMilliseconds: Int, delivered: UInt64 = 1_000_000, bandwidth: UInt64 = 0, minimum: Int = 53) -> QuicRateGovernor.Reading {
        .init(
            ceilingKbps: 30_000, backlogBytes: 0, deliveryRateBytesPerSecond: delivered, bandwidthBytesPerSecond: bandwidth,
            roundTrip: .milliseconds(roundTripMilliseconds), minimumRoundTrip: .milliseconds(minimum)
        )
    }

    @Test("a deep queue is cut by its depth even when the delivered rate is a stale peak that names the old capacity")
    func aStalePeakDoesNotSetTheCut() {
        var governor = warmedUp(7_921)
        // The phone log's episode: 11.6 Mbit/s still reported as delivered, round trip 411 ms against a minimum of 53.
        _ = governor.decide(swollen(411, delivered: 1_453_375))
        _ = governor.decide(swollen(411, delivered: 1_453_375))
        #expect(governor.targetKbps == 3_960)
    }

    @Test("after a cut the bitrate holds while the queue drains, then climbs again")
    func theQueueGetsTimeToDrain() {
        var governor = warmedUp(8_000)
        _ = governor.decide(swollen(400))
        _ = governor.decide(swollen(400))
        let cut = governor.targetKbps
        for _ in 0..<QuicRateGovernor.holdDecisions { _ = governor.decide(swollen(55)) }
        #expect(governor.targetKbps == cut)
        _ = governor.decide(swollen(55))
        #expect(governor.targetKbps > cut)
    }

    @Test("the capacity estimate cannot jump past where congestion last hit")
    func theEstimateRespectsTheKnee() {
        var governor = warmedUp(8_000)
        _ = governor.decide(swollen(400))
        _ = governor.decide(swollen(400))
        for _ in 0..<QuicRateGovernor.holdDecisions { _ = governor.decide(swollen(55)) }
        // 2.5 MB/s would be 12 000 kbps at 60 %, well past the 7 200 the overload was at.
        _ = governor.decide(swollen(55, bandwidth: 2_500_000))
        #expect(governor.targetKbps <= 7_200)
    }

    @Test("above the knee the climb is cautious, and the knee is forgotten after a while")
    func theClimbIsSlowNearTheKneeAndTheKneeExpires() {
        var governor = warmedUp(8_000)
        _ = governor.decide(swollen(400))
        _ = governor.decide(swollen(400))
        for _ in 0..<(QuicRateGovernor.holdDecisions + 12) { _ = governor.decide(swollen(55)) }
        let nearKnee = governor.targetKbps
        _ = governor.decide(swollen(55))
        #expect(governor.targetKbps <= Int(Double(nearKnee) * QuicRateGovernor.cautiousClimb) + 50)
        for _ in 0..<QuicRateGovernor.kneeLifetimeDecisions { _ = governor.decide(swollen(55, bandwidth: 2_500_000)) }
        #expect(governor.targetKbps > 7_200)
    }

    @Test("a queue growing on two decisions running backs off before it passes the tolerance")
    func aRisingQueueBacksOffEarly() {
        var governor = warmedUp(8_000)
        // Minimum 120 ms: the tolerance is 60 ms, and the queue grows 35 then 48 ms, under it both times.
        _ = governor.decide(swollen(155, minimum: 120))
        #expect(governor.targetKbps > 8_000)
        _ = governor.decide(swollen(168, minimum: 120))
        #expect(governor.targetKbps < 8_000)
    }

    @Test("a single bump in the round trip is not a trend")
    func oneBumpIsNotATrend() {
        var governor = warmedUp(8_000)
        _ = governor.decide(swollen(95))
        _ = governor.decide(swollen(60))
        _ = governor.decide(swollen(95))
        #expect(governor.targetKbps > 8_000)
    }

    @Test("a shared network's floor keeps a cut from starving the picture")
    func sharedNetworkFloorHolds() {
        var governor = QuicRateGovernor(startingKbps: 3_000, floorKbps: QuicRateGovernor.sharedNetworkFloorKbps)
        for _ in 0..<3 { _ = governor.decide(reading()) }
        for _ in 0..<6 { _ = governor.decide(reading(backlog: 400_000, delivered: 50_000, bandwidth: 50_000)) }
        #expect(governor.targetKbps == QuicRateGovernor.sharedNetworkFloorKbps)
    }

    @Test("a session that arrived on the LAN and never moved keeps the shared network's floor")
    func theFloorFollowsTheNetworkTheSessionIsOn() {
        let shared = QuicRateGovernor.sharedNetworkFloorKbps
        let narrow = QuicRateGovernor.floorKbps
        #expect(QuicRateGovernor.floor(peerHost: "::ffff:192.168.1.32", movedTo: nil) == shared)
        // Tailscale may be running over a phone network, and a relayed phone's address is the relay's.
        #expect(QuicRateGovernor.floor(peerHost: "100.89.206.86", movedTo: nil) == narrow)
        #expect(QuicRateGovernor.floor(peerHost: "65.21.127.107", movedTo: nil) == narrow)
        #expect(QuicRateGovernor.floor(peerHost: "65.21.127.107", movedTo: .lan) == shared)
        #expect(QuicRateGovernor.floor(peerHost: "192.168.1.32", movedTo: .relay) == narrow)
    }

    @Test("a round trip that stays swollen cannot pin the picture at the floor for good")
    func swollenRoundTripIsProbed() {
        var governor = warmedUp(400)
        let swollen = QuicRateGovernor.Reading(
            ceilingKbps: 20_000, backlogBytes: 0, deliveryRateBytesPerSecond: 0, bandwidthBytesPerSecond: 0,
            roundTrip: .milliseconds(140), minimumRoundTrip: .milliseconds(11)
        )
        for _ in 0..<QuicRateGovernor.probeEveryDecisions * 3 { _ = governor.decide(swollen) }
        #expect(governor.targetKbps > 400)
    }

    @Test("a late-answering phone on a trickle of picture does not hold the rate at the floor while the path has room")
    func lateAnswersOnAnEmptyPathDoNotPinTheRate() {
        var governor = warmedUp(400)
        // The log of a resume: 4 Mbit/s delivered, a round trip of 150 ms against a minimum of 7, nothing queued here.
        let lateButEmpty = QuicRateGovernor.Reading(
            ceilingKbps: 20_000, backlogBytes: 0, deliveryRateBytesPerSecond: 520_000, bandwidthBytesPerSecond: 0,
            roundTrip: .milliseconds(150), minimumRoundTrip: .milliseconds(7)
        )
        for _ in 0..<30 { _ = governor.decide(lateButEmpty) }
        #expect(governor.targetKbps >= 2_000)
    }

    @Test("a backlog still cuts the rate however much room the path seems to have")
    func aBacklogStillCutsOnAnApparentlyRoomyPath() {
        var governor = warmedUp(1_000)
        let backlogged = QuicRateGovernor.Reading(
            ceilingKbps: 20_000, backlogBytes: 300_000, deliveryRateBytesPerSecond: 2_000_000, bandwidthBytesPerSecond: 0,
            roundTrip: .milliseconds(150), minimumRoundTrip: .milliseconds(7)
        )
        _ = governor.decide(backlogged)
        #expect(governor.targetKbps < 1_000 || governor.targetKbps == QuicRateGovernor.floorKbps)
    }

    @Test("decisions are counted for the log of a held rate")
    func decisionsAreCounted() {
        var governor = QuicRateGovernor(startingKbps: 3_000)
        for _ in 0..<5 { _ = governor.decide(reading()) }
        #expect(governor.decisionCount == 5)
    }
}
