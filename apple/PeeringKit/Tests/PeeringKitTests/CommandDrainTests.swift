import Testing

@testable import PeeringKit

@Suite("A quit waits out the commands still running and lets no new one start")
struct CommandDrainTests {
    @Test func nothingRunningIsNothingToWaitFor() {
        #expect(CommandDrain().isIdle)
    }

    @Test func aCommandRunsUntilItEnds() {
        var drain = CommandDrain()

        let began = drain.begin()
        #expect(began)
        #expect(!drain.isIdle)

        drain.end()
        #expect(drain.isIdle)
    }

    @Test func everyCommandBegunHasToEnd() {
        var drain = CommandDrain()
        _ = drain.begin()
        _ = drain.begin()

        drain.end()
        #expect(!drain.isIdle)

        drain.end()
        #expect(drain.isIdle)
    }

    @Test func noCommandStartsOnceTheQuitHasClosedIt() {
        var drain = CommandDrain()
        drain.close()

        let began = drain.begin()

        #expect(!began)
        #expect(drain.isIdle)
    }

    @Test func aCommandBegunBeforeTheQuitIsStillWaitedFor() {
        var drain = CommandDrain()
        _ = drain.begin()

        drain.close()
        let beganAfterClosing = drain.begin()
        #expect(!beganAfterClosing)
        #expect(!drain.isIdle)

        drain.end()
        #expect(drain.isIdle)
    }
}
