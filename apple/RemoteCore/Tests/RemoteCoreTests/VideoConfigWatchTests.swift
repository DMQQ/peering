import Testing

@testable import RemoteCore

@Suite("Asking the Mac again for a stream description that never arrived")
struct VideoConfigWatchTests {
    @Test("nothing is asked before the wait has passed")
    func waitsFirst() {
        var watch = VideoConfigWatch()
        let asked = (watch.advance(now: 10 + VideoConfigWatch.waitBeforeAsking - 0.1, readyAt: 10, hasConfig: false, applies: true) == .ask)
        #expect(!asked)
    }

    @Test("a session with no description after the wait asks, then waits again before the next ask")
    func asksThenWaits() {
        var watch = VideoConfigWatch()
        let first = 10 + VideoConfigWatch.waitBeforeAsking
        let firstAsk = (watch.advance(now: first, readyAt: 10, hasConfig: false, applies: true) == .ask)
        let tooSoon = (watch.advance(now: first + 0.5, readyAt: 10, hasConfig: false, applies: true) == .ask)
        let secondAsk = (watch.advance(now: first + VideoConfigWatch.waitBeforeAsking, readyAt: 10, hasConfig: false, applies: true) == .ask)
        #expect(firstAsk)
        #expect(!tooSoon)
        #expect(secondAsk)
    }

    @Test("it stops after the allowed asks")
    func boundedAsks() {
        var watch = VideoConfigWatch()
        var asked = 0
        for tick in 0..<40 where watch.advance(now: 10 + Double(tick) * 0.5, readyAt: 10, hasConfig: false, applies: true) == .ask {
            asked += 1
        }
        #expect(asked == VideoConfigWatch.asksAllowed)
    }

    @Test("a described stream, a paused picture or an unready session never asks")
    func quietCases() {
        var watch = VideoConfigWatch()
        let described = (watch.advance(now: 100, readyAt: 10, hasConfig: true, applies: true) == .ask)
        let paused = (watch.advance(now: 100, readyAt: 10, hasConfig: false, applies: false) == .ask)
        let unready = (watch.advance(now: 100, readyAt: nil, hasConfig: false, applies: true) == .ask)
        #expect(!described)
        #expect(!paused)
        #expect(!unready)
    }

    @Test func unansweredAsksEndInOneRedial() {
        var watch = VideoConfigWatch()
        var steps: [VideoConfigWatch.Step] = []
        for tick in 0..<60 {
            let step = watch.advance(now: 10 + Double(tick) * 0.5, readyAt: 10, hasConfig: false, applies: true)
            if step != .wait { steps.append(step) }
        }
        #expect(steps == [.ask, .ask, .redial])
    }

    @Test func aDescriptionBeforeTheRedialCancelsIt() {
        var watch = VideoConfigWatch()
        _ = watch.advance(now: 12, readyAt: 10, hasConfig: false, applies: true)
        _ = watch.advance(now: 14, readyAt: 10, hasConfig: false, applies: true)
        _ = watch.advance(now: 15, readyAt: 10, hasConfig: true, applies: true)
        let later = watch.advance(now: 40, readyAt: nil, hasConfig: false, applies: true)
        #expect(later == .wait)
    }
}
