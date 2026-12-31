package pl.dmq.peering.session.controller

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.controller.ReturnCheck.Verdict
import pl.dmq.peering.session.testing.FakeClock
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

class ReturnCheckTest {
    private val clock = FakeClock(monotonic = 100.0)
    private val liveness = LivenessMonitor(clock)
    private val check = ReturnCheck(liveness)

    private fun after(seconds: Double): Verdict {
        clock.advance(seconds)
        return check.judge(clock.monotonicSeconds())
    }

    private fun answer(roundTrip: Double) {
        val ping = liveness.nextPing()
        clock.advance(roundTrip)
        liveness.onPong(Frame(MessageKind.Pong, ping.payload))
    }

    @Test
    fun aComputerThatAnswersNeitherOfTwoPingsIsGone() {
        check.begin(clock.monotonicSeconds())

        assertEquals(Verdict.WAITING, after(0.4))
        assertEquals("one late answer is a lost packet", Verdict.ASK_AGAIN, after(0.2))
        assertEquals(Verdict.WAITING, after(0.4))
        assertEquals(Verdict.UNANSWERED, after(0.2))
    }

    @Test
    fun anAnswerAfterTheReturnEndsTheCheck() {
        check.begin(clock.monotonicSeconds())
        after(0.6)
        answer(roundTrip = 0.01)

        assertEquals(Verdict.WAITING, after(10.0))
    }

    @Test
    fun anAnswerFromBeforeTheAppLeftSaysNothing() {
        answer(roundTrip = 0.01)
        clock.advance(20.0)
        check.begin(clock.monotonicSeconds())

        assertEquals(Verdict.ASK_AGAIN, after(0.6))
    }

    /** Four round trips and a fifth of a second: 1 s here, where the computer next door gets half of that. */
    @Test
    fun aSlowPathIsGivenLonger() {
        answer(roundTrip = 0.2)
        clock.advance(20.0)
        check.begin(clock.monotonicSeconds())

        assertEquals(Verdict.WAITING, after(0.95))
        assertEquals(Verdict.ASK_AGAIN, after(0.1))
        assertEquals(Verdict.WAITING, after(0.95))
        assertEquals(Verdict.UNANSWERED, after(0.1))
    }

    @Test
    fun leavingAgainCallsTheCheckOff() {
        check.begin(clock.monotonicSeconds())
        check.cancel()

        assertEquals(Verdict.WAITING, after(30.0))
    }
}
