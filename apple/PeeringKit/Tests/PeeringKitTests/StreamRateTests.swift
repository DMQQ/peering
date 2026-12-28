import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The picture's rate is the client's choice, under what the link carries and what the transport allows")
struct StreamRateTests {
    private typealias Rate = StreamRate<Int>

    private let preferred = VideoFallbackPolicy.preferredTransportBitrateKbps
    private let controlCeiling = VideoFallbackPolicy.controlChannelBitrateKbps

    private func clearReading(ceilingKbps: Int) -> QuicRateGovernor.Reading {
        QuicRateGovernor.Reading(ceilingKbps: ceilingKbps, backlogBytes: 0, deliveryRateBytesPerSecond: 0, bandwidthBytesPerSecond: 0)
    }

    @Test func aClientThatAskedForNothingGetsThePreferredRate() {
        let rate = Rate()

        #expect(rate.askedBitrateKbps == preferred)
        #expect(rate.bitrateKbps(countingLinkCap: true) == preferred)
        #expect(rate.requestedFramesPerSecond == nil)
    }

    @Test func whatTheClientAskedForIsItsCeiling() {
        var rate = Rate()
        rate.asked(bitrateKbps: 8_000)
        rate.asked(framesPerSecond: 30)

        #expect(rate.bitrateKbps(countingLinkCap: true) == 8_000)
        #expect(rate.requestedFramesPerSecond == 30)
    }

    @Test func onTheControlChannelThePictureIsHeldToThatChannelsCeiling() {
        var rate = Rate()
        rate.asked(bitrateKbps: controlCeiling * 4)
        rate.use(.control)

        #expect(rate.bitrateKbps(countingLinkCap: true) == controlCeiling)

        rate.use(.primary)
        #expect(rate.bitrateKbps(countingLinkCap: true) == controlCeiling * 4)
    }

    /// The capture size is fixed for the life of the stream and the measurement starts low, so counting it chose a quarter of the pixels for a whole session.
    @Test func theSizeOfTheCaptureIsChosenWithoutTheLinksMeasurement() {
        var rate = Rate()
        rate.asked(bitrateKbps: 8_000)
        #expect(rate.capFirstPicture(at: 1_500) == true)

        #expect(rate.bitrateKbps(countingLinkCap: true) == 1_500)
        #expect(rate.bitrateKbps(countingLinkCap: false) == 8_000)
    }

    @Test func theFirstPictureIsNotCappedAgainOnceSomethingIsInForce() {
        var rate = Rate()
        #expect(rate.capFirstPicture(at: 1_500) == true)
        #expect(rate.capFirstPicture(at: 900) == false)
        #expect(rate.bitrateKbps(countingLinkCap: true) == 1_500)
    }

    @Test func aMeasuredLinkIsNotCappedForItsFirstPicture() {
        var rate = Rate()
        _ = rate.govern(clearReading(ceilingKbps: preferred), on: 1, startingKbps: 3_000, floorKbps: 400)

        #expect(rate.capFirstPicture(at: 1_500) == false)
    }

    @Test func aLinksFirstReadingAlwaysSetsTheRate() throws {
        var rate = Rate()

        let governed = rate.govern(clearReading(ceilingKbps: preferred), on: 1, startingKbps: 3_000, floorKbps: 400)
        let cap = try #require(governed)

        #expect(rate.bitrateKbps(countingLinkCap: true) == min(preferred, cap))
        #expect(rate.governed?.targetKbps == cap)
    }

    /// A governor left from the previous session skipped the new one's warm-up, and the relay's first keyframe sent it to the floor.
    @Test func aNewLinkIsMeasuredFromTheStart() {
        var rate = Rate()
        for _ in 0..<5 { _ = rate.govern(clearReading(ceilingKbps: preferred), on: 1, startingKbps: 3_000, floorKbps: 400) }
        #expect(rate.governed?.decisionCount == 5)

        let first = rate.govern(clearReading(ceilingKbps: preferred), on: 2, startingKbps: 3_000, floorKbps: 400)

        #expect(rate.governed?.decisionCount == 1)
        #expect(first != nil)
    }

    @Test func theFloorFollowsThePathTheSessionIsOn() {
        var rate = Rate()
        _ = rate.govern(clearReading(ceilingKbps: preferred), on: 1, startingKbps: 500, floorKbps: 400)

        let raised = rate.govern(clearReading(ceilingKbps: preferred), on: 1, startingKbps: 500, floorKbps: 3_000)

        #expect((raised ?? 0) >= 3_000)
        #expect(rate.bitrateKbps(countingLinkCap: true) >= 3_000)
    }

    @Test func whenTheLinkGoesItsMeasurementGoesWithIt() {
        var rate = Rate()
        rate.asked(bitrateKbps: 8_000)
        #expect(rate.capFirstPicture(at: 1_500) == true)

        #expect(rate.linkGone() == true)
        #expect(rate.bitrateKbps(countingLinkCap: true) == 8_000)
        #expect(rate.governed == nil)
        #expect(rate.linkGone() == false)
    }

    /// The measurement belongs to the link, which is still there when a viewer pauses.
    @Test func forgettingTheClientsChoiceKeepsWhatTheLinkWasMeasuredToCarry() {
        var rate = Rate()
        rate.asked(bitrateKbps: 8_000)
        rate.asked(framesPerSecond: 30)
        rate.use(.control)
        #expect(rate.capFirstPicture(at: 1_500) == true)

        rate.forgetClientChoice()

        #expect(rate.transport == .primary)
        #expect(rate.requestedFramesPerSecond == nil)
        #expect(rate.askedBitrateKbps == preferred)
        #expect(rate.bitrateKbps(countingLinkCap: true) == 1_500)
    }
}
