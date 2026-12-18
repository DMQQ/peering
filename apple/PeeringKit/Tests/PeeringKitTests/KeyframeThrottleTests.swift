import Testing

@testable import PeeringKit

@Suite("Keyframe requests are spaced, and the phone stops asking in the background")
struct KeyframeThrottleTests {
    private let start = ContinuousClock.now

    @Test func theFirstRequestGoesAtOnce() {
        var throttle = KeyframeThrottle()
        #expect(throttle.decide(at: start) == .now)
    }

    @Test func aSecondRequestSoonAfterIsHeldForTheRestOfTheInterval() {
        var throttle = KeyframeThrottle()
        _ = throttle.decide(at: start)
        #expect(throttle.decide(at: start + .milliseconds(250)) == .wait(.milliseconds(500)))
    }

    @Test func requestsWhileOneIsHeldAreCoveredByIt() {
        var throttle = KeyframeThrottle()
        _ = throttle.decide(at: start)
        _ = throttle.decide(at: start + .milliseconds(100))
        #expect(throttle.decide(at: start + .milliseconds(200)) == .covered)
    }

    @Test func aRequestAfterTheIntervalGoesAtOnce() {
        var throttle = KeyframeThrottle()
        _ = throttle.decide(at: start)
        #expect(throttle.decide(at: start + .seconds(1)) == .now)
    }

    @Test func releasingTheHeldRequestRestartsTheInterval() {
        var throttle = KeyframeThrottle()
        _ = throttle.decide(at: start)
        _ = throttle.decide(at: start + .milliseconds(100))
        throttle.releaseHeld(at: start + .milliseconds(750))
        #expect(throttle.decide(at: start + .milliseconds(900)) == .wait(.milliseconds(600)))
    }

    @Test func theBackgroundAsksOnlyThroughPictureInPicture() {
        #expect(KeyframeAskPolicy.mayAsk(appIsBackground: false, pictureInPictureIsActive: false))
        #expect(!KeyframeAskPolicy.mayAsk(appIsBackground: true, pictureInPictureIsActive: false))
        #expect(KeyframeAskPolicy.mayAsk(appIsBackground: true, pictureInPictureIsActive: true))
    }
}
