package pl.dmq.peering.session.terminal

import org.junit.Assert.assertEquals
import org.junit.Test

class LogScrollTest {
    @Test
    fun nearTheBottomNewOutputPullsTheViewDown() {
        assertEquals(0f, LogScroll.follow(20f, added = 100f, slack = 24f, typing = false), 0f)
    }

    @Test
    fun scrolledUpTheSameLinesStayInView() {
        assertEquals(300f, LogScroll.follow(200f, added = 100f, slack = 24f, typing = false), 0f)
    }

    @Test
    fun typingReturnsToTheBottom() {
        assertEquals(0f, LogScroll.follow(200f, added = 0f, slack = 24f, typing = true), 0f)
    }
}
