import Testing

@testable import RemoteCore

@Suite("Waiting for a stream description that has not arrived, and asking the Mac again for it")
struct VideoConfigWatchTests {
    private var watch = VideoConfigWatch()

    /// Looks twice a second, as the session does, and returns every step that was not a wait with the time it was taken at.
    private mutating func run(
        from start: Double = 0, until end: Double, picturesArriveFrom: Double? = nil, hasConfigFrom: Double? = nil, appliesUntil: Double? = nil
    ) -> [(at: Double, step: VideoConfigWatch.Step)] {
        var taken: [(Double, VideoConfigWatch.Step)] = []
        var now = start
        while now <= end {
            let step = watch.advance(
                now: now, hasConfig: hasConfigFrom.map { now >= $0 } ?? false,
                picturesArrive: picturesArriveFrom.map { now >= $0 } ?? false, applies: appliesUntil.map { now < $0 } ?? true
            )
            if step != .wait { taken.append((now, step)) }
            now += 0.5
        }
        return taken
    }

    @Test("nothing is asked before the first wait has passed")
    mutating func waitsFirst() {
        #expect(run(until: VideoConfigWatch.waitBeforeAsking - 0.5).isEmpty)
    }

    @Test("a Mac that has sent nothing is asked three times, each ask given twice as long as the one before")
    mutating func asksAreSpacedFurtherApartEachTime() {
        let asks = run(until: VideoConfigWatch.patience - 0.5)
        #expect(asks.map(\.step) == [.ask, .ask, .ask])
        #expect(asks.map(\.at) == [3, 9, 21])
    }

    @Test("a Mac that has sent nothing for the whole of the patience is given up on, once")
    mutating func anUnstartedStreamIsGivenUpOnAtTheBound() {
        let steps = run(until: 120)
        #expect(steps.map(\.step) == [.ask, .ask, .ask, .giveUp])
        #expect(steps.last?.at == VideoConfigWatch.patience)
    }

    @Test("a slow Mac that describes its stream at twenty seconds was asked twice and is never given up on")
    mutating func aSlowMacIsWaitedFor() {
        let steps = run(until: 120, hasConfigFrom: 20)
        #expect(steps.map(\.step) == [.ask, .ask])
    }

    @Test("pictures arriving with no description mean it was lost on the way: two quick asks, then a redial")
    mutating func aLostDescriptionKeepsTheQuickRule() {
        let steps = run(until: 120, picturesArriveFrom: 0)
        #expect(steps.map(\.step) == [.ask, .ask, .redial])
        #expect(steps.map(\.at) == [3, 6, 12])
    }

    @Test("pictures that begin to arrive undescribed in the middle of a long wait start the quick rule from that moment")
    mutating func picturesArrivingLateStartTheQuickRule() {
        let steps = run(until: 120, picturesArriveFrom: 30)
        #expect(steps.map(\.step) == [.ask, .ask, .ask, .ask, .ask, .redial])
        #expect(steps.suffix(3).map(\.at) == [33, 36, 42])
    }

    @Test("a described stream, a paused picture or a session away from the front is never asked")
    mutating func quietCases() {
        #expect(run(until: 120, hasConfigFrom: 0).isEmpty)
        #expect(run(until: 120, appliesUntil: 0).isEmpty)
    }

    @Test("a picture paused in the middle of the wait starts the wait again when it is wanted back")
    mutating func aPauseStartsTheWaitAgain() {
        _ = run(until: 40)
        #expect(watch.advance(now: 40.5, hasConfig: false, picturesArrive: false, applies: false) == .wait)
        let steps = run(from: 41, until: 41 + VideoConfigWatch.patience)
        #expect(steps.map(\.step) == [.ask, .ask, .ask, .giveUp])
        #expect(steps.first?.at == 41 + VideoConfigWatch.waitBeforeAsking)
        #expect(steps.last?.at == 41 + VideoConfigWatch.patience)
    }

    @Test("a gap between looks longer than the watch leaves is the app not running, and the wait starts again after it")
    mutating func aFrozenAppIsNotCountedAsWaiting() {
        _ = run(until: 10)
        let resumedAt = 10 + ControlSilence.freezeGap + 60
        let steps = run(from: resumedAt, until: resumedAt + 10)
        #expect(steps.map(\.step) == [.ask, .ask])
        #expect(steps.first?.at == resumedAt + VideoConfigWatch.waitBeforeAsking)
    }

    @Test("a description that arrives before the bound ends the watch for good")
    mutating func aDescriptionEndsTheWatch() {
        let steps = run(until: 200, hasConfigFrom: 44)
        #expect(!steps.map(\.step).contains(.giveUp))
        #expect(steps.count == 3)
    }
}
