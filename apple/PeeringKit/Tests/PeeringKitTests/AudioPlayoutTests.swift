import Testing

@testable import PeeringKit

@Suite("How far ahead the phone keeps the Mac's sound")
struct AudioPlayoutTests {
    /// About what one ScreenCaptureKit buffer holds at 48 kHz.
    private let frame = 1024.0 / 48_000

    @Test("playback waits until enough is queued to ride out jitter, then starts once")
    func primesBeforeStarting() {
        var playout = AudioPlayout()
        #expect(playout.arrived(lasting: frame) == .schedule)
        #expect(playout.arrived(lasting: frame) == .schedule)
        #expect(playout.arrived(lasting: frame) == .scheduleAndStart)
        #expect(playout.isPlaying)
        #expect(playout.arrived(lasting: frame) == .schedule)
    }

    @Test("a burst after a stall is dropped past the ceiling instead of becoming lasting delay")
    func ceilingCapsTheDelay() {
        var playout = AudioPlayout()
        var dropped = 0
        for _ in 0..<50 where playout.arrived(lasting: frame) == .drop { dropped += 1 }
        #expect(playout.scheduledSeconds <= AudioPlayout.ceilingSeconds)
        #expect(dropped == 50 - Int(AudioPlayout.ceilingSeconds / frame))
        #expect(playout.dropped == dropped)
    }

    @Test("running dry pauses playback until it is primed again")
    func underrunReprimes() {
        var playout = AudioPlayout()
        for _ in 0..<3 { _ = playout.arrived(lasting: frame) }
        let generation = playout.generation
        #expect(playout.played(lasting: frame, generation: generation) == false)
        #expect(playout.played(lasting: frame, generation: generation) == false)
        #expect(playout.played(lasting: frame, generation: generation) == true)
        #expect(playout.isPlaying == false)
        #expect(playout.underruns == 1)

        #expect(playout.arrived(lasting: frame) == .schedule, "One late frame alone would play into another gap")
        #expect(playout.arrived(lasting: frame) == .schedule)
        #expect(playout.arrived(lasting: frame) == .scheduleAndStart)
    }

    @Test("steady arrival keeps the delay where it started instead of creeping")
    func steadyStateHoldsItsLead() {
        var playout = AudioPlayout()
        for _ in 0..<3 { _ = playout.arrived(lasting: frame) }
        for _ in 0..<500 {
            _ = playout.played(lasting: frame, generation: playout.generation)
            _ = playout.arrived(lasting: frame)
        }
        #expect(abs(playout.scheduledSeconds - 3 * frame) < 1e-9)
        #expect(playout.underruns == 0)
    }

    @Test("frames flushed by a stop do not count against what is scheduled after it")
    func resetIgnoresOldFrames() {
        var playout = AudioPlayout()
        for _ in 0..<4 { _ = playout.arrived(lasting: frame) }
        let before = playout.generation
        playout.reset()
        _ = playout.arrived(lasting: frame)
        for _ in 0..<4 { #expect(playout.played(lasting: frame, generation: before) == false) }
        #expect(abs(playout.scheduledSeconds - frame) < 1e-9)
    }

    @Test("an empty or broken frame is dropped", arguments: [0.0, -1, .infinity, .nan])
    func nonsenseIsDropped(seconds: Double) {
        var playout = AudioPlayout()
        #expect(playout.arrived(lasting: seconds) == .drop)
        #expect(playout.scheduledSeconds == 0)
    }
}
