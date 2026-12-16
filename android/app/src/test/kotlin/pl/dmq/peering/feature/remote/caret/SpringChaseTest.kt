package pl.dmq.peering.feature.remote.caret

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SpringChaseTest {
    private val frame = 1.0 / 120

    @Test
    fun `reaches its target without overshooting`() {
        val chase = SpringChase(0.0)
        var highest = 0.0
        repeat(240) {
            chase.step(100.0, frame, 0.4)
            highest = maxOf(highest, chase.value)
        }

        assertTrue(highest <= 100.000001)
        assertTrue(chase.hasSettled(100.0, 0.5))
    }

    @Test
    fun `keeps its speed when the target moves on`() {
        val chase = SpringChase(0.0)
        repeat(12) { chase.step(100.0, frame, 0.4) }
        val before = chase.velocity

        chase.step(120.0, frame, 0.4)

        assertTrue(before > 0)
        assertTrue(chase.velocity >= before)
    }

    @Test
    fun `a long frame lands instead of overshooting`() {
        val chase = SpringChase(0.0)

        chase.step(50.0, 5.0, 0.4)

        assertTrue(chase.hasSettled(50.0, 0.01))
        assertEquals(50.0, chase.value, 0.01)
    }

    @Test
    fun `a moving chase has not settled`() {
        val chase = SpringChase(0.0)

        chase.step(100.0, frame, 0.4)

        assertFalse(chase.hasSettled(100.0, 0.5))
    }
}
