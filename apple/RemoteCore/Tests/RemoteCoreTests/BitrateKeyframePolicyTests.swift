import Foundation
import Testing

@testable import RemoteCore

@Suite("Keyframes forced by a bitrate change")
struct BitrateKeyframePolicyTests {
    private let start = ContinuousClock.now

    @Test("the first rate, a cut, an unchanged rate and a small climb force nothing")
    func ordinaryChangesForceNothing() {
        var policy = BitrateKeyframePolicy()
        let forced = [
            policy.change(to: 4_000_000, now: start),
            policy.change(to: 2_000_000, now: start + .milliseconds(500)),
            policy.change(to: 2_000_000, now: start + .seconds(1)),
            policy.change(to: 2_400_000, now: start + .milliseconds(1500)),
        ]
        #expect(forced == [false, false, false, false])
    }

    @Test("a large rise forces one keyframe, and another only after the gap")
    func largeRiseIsRateLimited() {
        var policy = BitrateKeyframePolicy()
        _ = policy.change(to: 1_000_000, now: start)
        let first = policy.change(to: 2_000_000, now: start + .seconds(1))
        _ = policy.change(to: 1_000_000, now: start + .seconds(2))
        let tooSoon = policy.change(to: 2_000_000, now: start + .seconds(3))
        _ = policy.change(to: 1_000_000, now: start + .seconds(5))
        let afterGap = policy.change(to: 2_000_000, now: start + .seconds(7))
        #expect(first)
        #expect(!tooSoon)
        #expect(afterGap)
    }

    @Test("a governor climbing every half second forces at most one keyframe in five seconds")
    func steadyClimbStaysQuiet() {
        var policy = BitrateKeyframePolicy()
        var rate = 1_000_000.0
        var forced = 0
        for step in 0..<10 {
            if policy.change(to: Int(rate), now: start + .milliseconds(500 * step)) { forced += 1 }
            rate *= 1.15
        }
        #expect(forced <= 1)
    }
}
