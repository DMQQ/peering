import Darwin
import Foundation
import Testing

@testable import RemoteCore

@Suite("The session clock counts time the device slept")
struct SessionClockTests {
    private func seconds(_ machTicks: UInt64) -> Double {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return Double(machTicks) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000_000
    }

    @Test("it runs ahead of uptime by exactly the time this machine has spent asleep since boot")
    func includesSleep() {
        let asleep = seconds(mach_continuous_time()) - seconds(mach_absolute_time())
        let ahead = SessionClock.seconds() - Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
        #expect(abs(ahead - asleep) < 0.05)
    }

    @Test("a stamp in seconds turned into an instant and back lands where it was, and keeps its distance from another")
    func secondsAndInstantsAreOneScale() {
        let stamp = SessionClock.seconds()
        let instant = SessionClock.instant(atSeconds: stamp)
        #expect(abs(SessionClock.seconds(at: instant) - stamp) < 0.000_001)
        #expect(abs((SessionClock.instant(atSeconds: stamp + 2.5) - instant).seconds - 2.5) < 0.000_001)
        #expect(abs(SessionClock.seconds(at: instant + .milliseconds(1500)) - (stamp + 1.5)) < 0.000_001)
    }

    @Test("its instant is the moment its seconds say, read on the clock a sleep is timed by")
    func nowIsTheSameMoment() {
        let before = SessionClock.seconds()
        let now = SessionClock.now
        let after = SessionClock.seconds()
        let read = SessionClock.seconds(at: now)
        #expect(read >= before - 0.000_001 && read <= after + 0.000_001)
        #expect(abs((ContinuousClock.now - now).seconds) < 0.05)
    }

    @Test("it never runs backwards")
    func monotonic() {
        let first = SessionClock.nanoseconds()
        #expect(SessionClock.nanoseconds() >= first)
    }
}
