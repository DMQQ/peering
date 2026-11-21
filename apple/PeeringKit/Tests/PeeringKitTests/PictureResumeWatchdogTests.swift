import Testing

@testable import PeeringKit

@Suite("The picture resume watchdog")
struct PictureResumeWatchdogTests {
    @Test("the first silence asks again, the second reopens the connection, then it stops")
    func escalates() {
        #expect(PictureResumeWatchdog.step(afterAttempts: 0) == .askAgain)
        #expect(PictureResumeWatchdog.step(afterAttempts: 1) == .reopenConnection)
        #expect(PictureResumeWatchdog.step(afterAttempts: 2) == .giveUp)
    }

    @Test("every nudge has a wait before it")
    func waitsCoverEveryNudge() {
        #expect(PictureResumeWatchdog.waits.count == 2)
    }
}
