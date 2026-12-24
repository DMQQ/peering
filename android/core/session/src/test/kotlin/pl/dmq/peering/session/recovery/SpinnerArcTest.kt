package pl.dmq.peering.session.recovery

import org.junit.Assert.assertEquals
import org.junit.Test

class SpinnerArcTest {
    @Test
    fun oneTurnTakes1150Milliseconds() {
        assertEquals(0.0, SpinnerArc.turnDegrees(0), 0.001)
        assertEquals(180.0, SpinnerArc.turnDegrees(575), 0.001)
        assertEquals(180.0, SpinnerArc.turnDegrees(1_150L * 7 + 575), 0.001)
    }

    @Test
    fun theLengthBreathesBetween44PercentAndFullOverEightTenthsOfATurn() {
        assertEquals(0.44, SpinnerArc.breath(0), 0.001)
        assertEquals(1.0, SpinnerArc.breath(920), 0.001)
        assertEquals(0.44, SpinnerArc.breath(1_840), 0.001)
        assertEquals(0.72, SpinnerArc.breath(460), 0.001)
    }

    @Test
    fun theArcIsLongerTheFurtherTheStepsHaveGot() {
        assertEquals(0.12, SpinnerArc.length(0.0), 0.001)
        assertEquals(0.5, SpinnerArc.length(1.0), 0.001)
    }
}
