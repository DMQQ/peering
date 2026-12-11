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

    @Test("every nudge short of giving up has a wait before it")
    func waitsCoverEveryNudge() {
        var attempts = 0
        while PictureResumeWatchdog.step(afterAttempts: attempts) != .giveUp {
            #expect(PictureResumeWatchdog.waits.indices.contains(attempts))
            attempts += 1
        }
        #expect(attempts > 0)
    }
}
