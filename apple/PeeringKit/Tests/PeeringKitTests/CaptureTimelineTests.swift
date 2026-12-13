import Foundation
import RemoteCore
import Testing
@testable import PeeringKit

struct CaptureTimelineTests {
    private let chrome = CaptureSource.window(4_242)

    @Test func theFirstFrameIsTimedOncePerCapture() {
        var timeline = CaptureTimeline()
        let start = ContinuousClock.now
        timeline.captureStarted(chrome, at: start)
        let firstFrame = timeline.firstFrame(from: chrome, at: start + .milliseconds(1_500))
        let laterFrame = timeline.firstFrame(from: chrome, at: start + .seconds(2))
        #expect(firstFrame == .milliseconds(1_500))
        #expect(laterFrame == nil)
    }

    @Test func aFrameStillDrainingFromThePreviousSourceIsNotTheFirstFrame() {
        var timeline = CaptureTimeline()
        let start = ContinuousClock.now
        timeline.captureStarted(chrome, at: start)
        let drainingFrame = timeline.firstFrame(from: .display(1), at: start + .milliseconds(10))
        let firstFrame = timeline.firstFrame(from: chrome, at: start + .milliseconds(40))
        #expect(drainingFrame == nil)
        #expect(firstFrame == .milliseconds(40))
    }

    @Test func aNewCaptureTimesItsOwnFirstFrame() {
        var timeline = CaptureTimeline()
        let start = ContinuousClock.now
        timeline.captureStarted(chrome, at: start)
        _ = timeline.firstFrame(from: chrome, at: start + .seconds(1))
        timeline.captureStarted(chrome, at: start + .seconds(5))
        let restartedFirstFrame = timeline.firstFrame(from: chrome, at: start + .seconds(6))
        #expect(restartedFirstFrame == .seconds(1))
    }

    @Test func aHeartbeatReportsTheIntervalSinceTheLastOne() {
        var timeline = CaptureTimeline()
        let start = ContinuousClock.now
        let began = timeline.beginWatching(health(sent: 100, bytes: 1_000_000), at: start)
        let interval = timeline.heartbeat(health(sent: 160, bytes: 1_750_000), at: start + .seconds(60), watched: true)
        #expect(began)
        #expect(interval?.counts.framesSent == 60)
        #expect(interval?.kilobitsPerSecond == 100)
        #expect(interval?.seconds == 60)
    }

    @Test func watchingTwiceKeepsTheFirstBaseline() {
        var timeline = CaptureTimeline()
        let start = ContinuousClock.now
        let began = timeline.beginWatching(health(sent: 0, bytes: 0), at: start)
        let beganAgain = timeline.beginWatching(health(sent: 50, bytes: 0), at: start + .seconds(1))
        #expect(began)
        #expect(beganAgain == false)
    }

    @Test func theHeartbeatEndsOnceNobodyIsWatching() {
        var timeline = CaptureTimeline()
        let start = ContinuousClock.now
        _ = timeline.beginWatching(health(sent: 0, bytes: 0), at: start)
        let unwatched = timeline.heartbeat(health(sent: 10, bytes: 0), at: start + .seconds(60), watched: false)
        #expect(unwatched == nil)
        #expect(timeline.isWatching == false)
    }

    @Test func aFrameBeforeAnyCaptureStartedIsNotTimed() {
        var timeline = CaptureTimeline()
        let frame = timeline.firstFrame(from: chrome, at: .now)
        #expect(frame == nil)
    }

    @Test func aHeartbeatWithoutABaselineReportsNothingEvenWhileWatched() {
        var timeline = CaptureTimeline()
        let beat = timeline.heartbeat(health(sent: 10, bytes: 0), at: .now, watched: true)
        #expect(beat == nil)
        #expect(timeline.isWatching == false)
    }

    @Test func watchingCanBeginAgainAfterTheHeartbeatEnded() {
        var timeline = CaptureTimeline()
        let start = ContinuousClock.now
        _ = timeline.beginWatching(health(sent: 0, bytes: 0), at: start)
        _ = timeline.heartbeat(health(sent: 0, bytes: 0), at: start + .seconds(60), watched: false)
        let beganAgain = timeline.beginWatching(health(sent: 0, bytes: 0), at: start + .seconds(61))
        #expect(beganAgain)
    }

    @Test func twoSamplesTakenTogetherDoNotMakeAnAbsurdRate() {
        let interval = health(sent: 1, bytes: 125_000).interval(since: health(sent: 0, bytes: 0), over: .milliseconds(1))
        #expect(interval.kilobitsPerSecond == 1_000)
        #expect(interval.seconds == 1)
    }

    @Test func anIntervalWithNothingSentReportsZeroRate() {
        let still = health(sent: 5, bytes: 4_000)
        let interval = still.interval(since: still, over: .seconds(60))
        #expect(interval.kilobitsPerSecond == 0)
        #expect(interval.counts.framesSent == 0)
    }

    @Test func aCounterThatWentBackwardsIsReadAsAResetNotANegativeCount() {
        let interval = health(sent: 25, bytes: 200_000).interval(since: health(sent: 400, bytes: 9_000_000), over: .seconds(60))
        #expect(interval.counts.framesSent == 25)
        #expect(interval.counts.bytesSent == 200_000)
    }

    private func health(sent: Int, bytes: Int) -> HostVideoHealth {
        HostVideoHealth(
            framesDelivered: sent, idleSamples: 0, framesEncoded: sent, encoderDropped: 0, framesSent: sent,
            sendDropped: 0, droppedAwaitingKeyframe: 0, keyframesSent: 1, bytesSent: bytes
        )
    }
}
