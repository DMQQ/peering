import Testing

@testable import RemoteCore

struct PictureWatchdogTests {
    private var watchdog = PictureWatchdog()

    private mutating func tick(_ now: Double, picture: Double? = 0, reply: Double? = nil, roundTrip: Double? = nil, applies: Bool = true) -> PictureWatchdog.Decision {
        watchdog.advance(now: now, lastPictureAt: picture, lastControlReplyAt: reply ?? now, controlRoundTripMilliseconds: roundTrip, applies: applies)
    }

    @Test mutating func aRecentPictureIsLeftAlone() {
        #expect(tick(2) == .none)
    }

    @Test mutating func silenceOnALiveControlChannelAsksForAKeyframe() {
        #expect(tick(4) == .requestKeyframe)
    }

    @Test mutating func aSilentControlChannelIsNotThisWatchdogsCase() {
        #expect(tick(10, reply: 1) == .none)
    }

    @Test mutating func aSessionTheWatchdogDoesNotCoverIsNeverAsked() {
        #expect(tick(30, applies: false) == .none)
    }

    @Test func aDescribedStreamWithNoFrameCountsSilenceFromReady() {
        #expect(PictureWatchdog.silenceStart(lastPictureAt: nil, readyAt: 5, hasVideoConfig: true) == 5)
        #expect(PictureWatchdog.silenceStart(lastPictureAt: nil, readyAt: 5, hasVideoConfig: false) == nil)
        #expect(PictureWatchdog.silenceStart(lastPictureAt: 9, readyAt: 5, hasVideoConfig: true) == 9)
    }

    @Test mutating func noPictureYetMeansNoClockIsRunning() {
        #expect(tick(30, picture: nil) == .none)
    }

    @Test mutating func theAskIsNotRepeatedInsideTheGap() {
        #expect(tick(4) == .requestKeyframe)
        #expect(tick(6) == .none)
    }

    @Test mutating func threeUnansweredAsksEndTheSession() {
        #expect(tick(4) == .requestKeyframe)
        #expect(tick(8) == .requestKeyframe)
        #expect(tick(12) == .requestKeyframe)
        #expect(tick(16) == .redial)
    }

    @Test mutating func aStillScreenThatAnswersIsNeverRedialled() {
        var picture = 0.0
        var now = 4.0
        for _ in 0..<10 {
            let decision = tick(now, picture: picture)
            if decision == .requestKeyframe { picture = now + 0.3 }
            #expect(decision != .redial)
            now += 70
        }
    }

    @Test mutating func eachAnswerLengthensTheGapBeforeTheNextAsk() {
        #expect(tick(4) == .requestKeyframe)
        #expect(tick(5, picture: 4.3) == .none)
        #expect(tick(8, picture: 4.3) == .none)
        #expect(tick(10, picture: 4.3) == .requestKeyframe)
    }

    @Test mutating func aMovingScreenBringsTheGapBack() {
        #expect(tick(4) == .requestKeyframe)
        #expect(tick(5, picture: 4.3) == .none)
        #expect(tick(20, picture: 19) == .none)
        #expect(tick(24.5, picture: 19) == .requestKeyframe)
    }

    @Test mutating func resetForgetsTheCount() {
        #expect(tick(4) == .requestKeyframe)
        #expect(tick(8) == .requestKeyframe)
        watchdog.reset()
        #expect(tick(12) == .requestKeyframe)
        #expect(tick(16) == .requestKeyframe)
        #expect(tick(20) == .requestKeyframe)
        #expect(tick(24) == .redial)
    }

    @Test mutating func aSlowLinkIsNeverRedialledForAMissingPicture() {
        var now = 4.0
        var asks = 0
        for _ in 0..<40 {
            let decision = tick(now, roundTrip: 3_900)
            #expect(decision != .redial)
            if decision == .requestKeyframe { asks += 1 }
            now += 2
        }
        #expect(asks > 0)
    }

    @Test mutating func onASlowLinkEveryAskDoublesTheWaitForTheNext() {
        #expect(tick(4, roundTrip: 3_000) == .requestKeyframe)
        #expect(tick(8, roundTrip: 3_000) == .none)
        #expect(tick(9.5, roundTrip: 3_000) == .requestKeyframe)
        #expect(tick(18, roundTrip: 3_000) == .none)
        #expect(tick(20, roundTrip: 3_000) == .requestKeyframe)
    }

    @Test mutating func aHealthyLinkStillGivesUpOnThreeUnansweredAsks() {
        #expect(tick(4, roundTrip: 40) == .requestKeyframe)
        #expect(tick(8, roundTrip: 40) == .requestKeyframe)
        #expect(tick(12, roundTrip: 40) == .requestKeyframe)
        #expect(tick(16, roundTrip: 40) == .redial)
    }
}
