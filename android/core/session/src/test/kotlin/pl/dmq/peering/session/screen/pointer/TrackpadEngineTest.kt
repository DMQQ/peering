package pl.dmq.peering.session.screen.pointer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.screen.pointer.TrackpadEngine.Event

class TrackpadEngineTest {
    private val pad = ScreenSize(400.0, 200.0)
    private val screen = ScreenSize(1600.0, 1000.0)

    @Test
    fun `the same distance sideways and upward moves the pointer the same distance`() {
        val across = TrackpadEngine.travel(ScreenSize(40 / pad.width, 0.0), pad, screen)
        val up = TrackpadEngine.travel(ScreenSize(0.0, 40 / pad.height), pad, screen)

        assertEquals(across.width, up.height, 0.0)
        assertEquals(160.0, across.width, 0.0)
    }

    @Test
    fun `an unmeasured pad has no travel`() {
        val travel = TrackpadEngine.travel(ScreenSize(1.0, 1.0), ScreenSize.ZERO, ScreenSize(10.0, 10.0))

        assertEquals(ScreenSize.ZERO, travel)
    }

    @Test
    fun `finger travel moves the pointer from where the computer says it is`() {
        val engine = TrackpadEngine(sensitivity = 1.0)
        engine.adopt(0.5, 0.5)

        assertEquals(listOf(Event.Move(1.0, 0.5)), engine.move(50.0, 0.0, 100.0, 100.0))
    }

    @Test
    fun `the default sensitivity crosses 1_4 screens in one pad width`() {
        val engine = TrackpadEngine()
        engine.adopt(0.0, 0.0)
        engine.move(50.0, 0.0, 100.0, 100.0)

        assertEquals(0.7, engine.x, 1e-9)
    }

    @Test
    fun `the pointer stays on the screen`() {
        val engine = TrackpadEngine(sensitivity = 1.0)
        engine.adopt(0.9, 0.1)
        engine.move(500.0, -500.0, 100.0, 100.0)

        assertEquals(1.0, engine.x, 0.0)
        assertEquals(0.0, engine.y, 0.0)
    }

    @Test
    fun `a tap clicks where the pointer is`() {
        val engine = TrackpadEngine()
        engine.adopt(0.25, 0.75)
        val move = Event.Move(0.25, 0.75)

        assertEquals(listOf(move, Event.Press(false), Event.Release(false)), engine.tap())
        assertEquals(listOf(move, Event.Press(true), Event.Release(true)), engine.twoFingerTap())
    }

    @Test
    fun `a drag holds the button until it ends and ending twice releases once`() {
        val engine = TrackpadEngine()

        assertTrue(Event.Press(false) in engine.beginDrag())
        assertTrue(engine.isDragging)
        assertTrue(engine.beginDrag().isEmpty())
        assertEquals(listOf(Event.Release(false)), engine.endDrag())
        assertFalse(engine.isDragging)
        assertTrue(engine.endDrag().isEmpty())
    }

    @Test
    fun `scrolling is sent in pixels`() {
        assertEquals(listOf(Event.Scroll(2.0, -6.0)), TrackpadEngine().scroll(1.0, -3.0))
    }

    @Test
    fun `a pad with no size moves nothing`() {
        assertTrue(TrackpadEngine().move(10.0, 10.0, 0.0, 0.0).isEmpty())
    }
}
