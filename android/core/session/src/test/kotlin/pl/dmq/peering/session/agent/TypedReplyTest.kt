package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TypedReplyTest {
    @Test
    fun wordsKeepTheirTrailingSpaces() {
        assertEquals(listOf(0, 4, 9), TypedReply.tokenStarts("one two  three"))
        assertEquals(emptyList<Int>(), TypedReply.tokenStarts(""))
    }

    @Test
    fun whatWasThereOnArrivalShowsAtOnce() {
        val reply = TypedReply()
        reply.advance(3, now = 10.0)
        assertEquals(1f, reply.opacity(2, 10.0), 0f)
        assertTrue(reply.isSettled(10.0))
    }

    @Test
    fun laterWordsFadeInOneAfterAnother() {
        val reply = TypedReply()
        reply.advance(1, now = 0.0)
        reply.advance(3, now = 1.0)
        assertEquals(1f, reply.opacity(0, 1.0), 0f)
        assertEquals(0f, reply.opacity(1, 1.0), 0f)
        assertTrue(reply.opacity(1, 1.1) > reply.opacity(2, 1.1))
        assertFalse(reply.isSettled(1.1))
        assertEquals(1f, reply.opacity(2, 1.4), 0f)
    }

    @Test
    fun aLargeBurstNeverLagsMoreThanTheSpread() {
        val reply = TypedReply()
        reply.advance(0, now = 0.0)
        reply.advance(100, now = 1.0)
        assertEquals(1f, reply.opacity(99, 1.0 + 0.12 + 0.35), 0.001f)
    }

    @Test
    fun aShorterTextDropsTheTail() {
        val reply = TypedReply()
        reply.advance(1, now = 0.0)
        reply.advance(5, now = 1.0)
        reply.advance(1, now = 1.0)
        assertTrue(reply.isSettled(1.0))
    }

    @Test
    fun theCursorHoldsSolidWhileWordsLandThenBreathes() {
        val reply = TypedReply()
        reply.advance(1, now = 0.0)
        assertEquals(1f, reply.cursorOpacity(0.3), 0f)
        assertEquals(0.55f, reply.cursorOpacity(0.4 + 0.6), 0.001f)
    }
}
