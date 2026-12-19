import Testing

@testable import PeeringKit

@Suite("Keyframe requests are spaced, and the phone stops asking in the background")
struct KeyframeThrottleTests {
    private let start = ContinuousClock.now

    @Test func theFirstFewRequestsGoAtOnce() {
        var throttle = KeyframeThrottle()
        for offset in 0..<KeyframeThrottle.burst {
            #expect(throttle.decide(at: start + .milliseconds(offset * 50)) == .now)
        }
    }

    @Test func aRequestOverTheAllowanceIsHeldUntilTheOldestLeavesTheWindow() {
        var throttle = KeyframeThrottle()
        for offset in 0..<KeyframeThrottle.burst { _ = throttle.decide(at: start + .milliseconds(offset * 100)) }
        #expect(throttle.decide(at: start + .milliseconds(500)) == .wait(.milliseconds(2500)))
    }

    @Test func requestsWhileOneIsHeldAreCoveredByIt() {
        var throttle = KeyframeThrottle()
        for offset in 0..<KeyframeThrottle.burst { _ = throttle.decide(at: start + .milliseconds(offset * 100)) }
        _ = throttle.decide(at: start + .milliseconds(500))
        #expect(throttle.decide(at: start + .milliseconds(600)) == .covered)
    }

    @Test func aRequestAfterTheWindowGoesAtOnce() {
        var throttle = KeyframeThrottle()
        for _ in 0..<KeyframeThrottle.burst { _ = throttle.decide(at: start) }
        #expect(throttle.decide(at: start + .seconds(4)) == .now)
    }

    @Test func aFloodIsBoundedToTheAllowanceEachWindow() {
        var throttle = KeyframeThrottle()
        var clock = start
        var sent = 0
        // Ten requests a second for thirty seconds, each made as soon as the last was answered.
        while clock - start < .seconds(30) {
            switch throttle.decide(at: clock) {
            case .now: sent += 1
            case .wait(let remaining):
                clock += remaining
                throttle.releaseHeld(at: clock)
                sent += 1
            case .covered: break
            }
            clock += .milliseconds(100)
        }
        #expect(sent <= 31)
    }

    @Test func theBackgroundAsksOnlyThroughPictureInPicture() {
        #expect(KeyframeAskPolicy.mayAsk(appIsBackground: false, pictureInPictureIsActive: false))
        #expect(!KeyframeAskPolicy.mayAsk(appIsBackground: true, pictureInPictureIsActive: false))
        #expect(KeyframeAskPolicy.mayAsk(appIsBackground: true, pictureInPictureIsActive: true))
    }
}
