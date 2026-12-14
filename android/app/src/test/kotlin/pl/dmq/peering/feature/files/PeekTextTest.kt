package pl.dmq.peering.feature.files

import org.junit.Assert.assertEquals
import org.junit.Test

class PeekTextTest {
    @Test
    fun `a short file shows whole`() {
        assertEquals("one\ntwo", PeekText.of(listOf("one", "two")))
    }

    @Test
    fun `a large file is cut at four thousand characters`() {
        assertEquals(PeekText.LIMIT, PeekText.of(List(2_000) { "line of text" }).length)
    }
}
