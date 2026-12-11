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

    @Test("it never runs backwards")
    func monotonic() {
        let first = SessionClock.nanoseconds()
        #expect(SessionClock.nanoseconds() >= first)
    }
}
