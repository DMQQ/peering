package pl.dmq.peering.session.clipboard

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.MAX_CONTROL_PAYLOAD

class ClipboardTextLimitTest {
    private val limit = ClipboardTextLimit.MAXIMUM_ENCODED_BYTES

    @Test
    fun theLimitLeavesRoomUnderTheHostsControlLimit() {
        assertEquals(MAX_CONTROL_PAYLOAD - 2 * 1024, limit)
    }

    @Test
    fun shortTextFits() {
        assertNull(ClipboardTextLimit.oversizeBytes("hello"))
    }

    @Test
    fun textOverTheLimitReportsItsSize() {
        assertEquals(limit + 1, ClipboardTextLimit.oversizeBytes("a".repeat(limit + 1)))
    }

    @Test
    fun textThatOnlyOverflowsOnceEscapedIsRefused() {
        val quotes = "\"".repeat(limit * 3 / 4)

        assertTrue(ClipboardTextLimit.oversizeBytes(quotes)!! > limit)
    }
}
