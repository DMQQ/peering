package pl.dmq.peering.session.controller

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.connection.CarryOverPolicy
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.controller.SilenceWatch.Outcome
import pl.dmq.peering.session.testing.FakeClock

class SilenceWatchTest {
    private val clock = FakeClock(monotonic = 100.0)
    private val liveness = LivenessMonitor(clock)
    private val watch = SilenceWatch(clock, liveness, readyAtSeconds = 100.0)

    private fun check(after: Double): Outcome {
        clock.advance(after)
        return watch.check(backgrounded = false)
    }

    @Test
    fun theMoveWaitStartsAtTheNextCheckNotAtTheMove() {
        check(0.25)
        watch.noteMove(ontoRelay = true, awaitsValidation = false)
        clock.advance(1.0)

        assertEquals(Outcome.Healthy, watch.check(backgrounded = false))
        assertEquals(Outcome.Healthy, check(0.1))
        assertEquals(Outcome.MoveUnanswered, check(1.2))
    }

    @Test
    fun aMoveOntoADirectPathWaitsLongerThanOneOntoTheRelay() {
        check(0.25)
        watch.noteMove(ontoRelay = false, awaitsValidation = false)
        check(0.25)

        assertEquals(Outcome.Healthy, check(CarryOverPolicy.ANSWER_AFTER_MOVE_SECONDS + 0.1))
        assertEquals(Outcome.MoveUnanswered, check(1.0))
    }

    @Test
    fun anAppFrozenAfterAMoveIsNotCountedAsTheHostsSilence() {
        check(0.25)
        watch.noteMove(ontoRelay = true, awaitsValidation = false)
        check(0.25)

        assertEquals(Outcome.Healthy, check(4.0))
        assertEquals(Outcome.Healthy, check(0.25))
        assertEquals(Outcome.Healthy, check(0.5))
        assertEquals(Outcome.MoveUnanswered, check(0.6))
    }

    @Test
    fun aChannelQuietPastTheLimitIsReportedAsQuiet() {
        var outcome = Outcome.Healthy
        repeat(27) { outcome = check(0.25) }

        assertEquals(Outcome.Quiet, outcome)
    }

    @Test
    fun aMoveThatAwaitsValidationStartsNoClockUntilThePathValidates() {
        check(0.25)
        watch.noteMove(ontoRelay = true, awaitsValidation = true)

        assertEquals(Outcome.Healthy, check(3.0))
        watch.pathValidated()
        assertEquals(Outcome.Healthy, check(1.0))
        assertEquals(Outcome.MoveUnanswered, check(0.5))
    }

    @Test
    fun aMoveWhosePathNeverValidatesIsJudgedOnceTheGraceHasPassed() {
        check(0.25)
        watch.noteMove(ontoRelay = true, awaitsValidation = true)

        assertEquals(Outcome.Healthy, check(2.0))
        assertEquals(Outcome.Healthy, check(1.1))
        assertEquals(Outcome.MoveUnanswered, check(CarryOverPolicy.ANSWER_AFTER_MOVE_SECONDS + 0.1))
    }

    @Test
    fun aMoveTheConnectionRefusedOwesNoAnswer() {
        check(0.25)
        watch.noteMove(ontoRelay = true, awaitsValidation = true)
        watch.cancelMove()

        assertEquals(Outcome.Healthy, check(5.0))
    }
}
