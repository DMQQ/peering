package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TranscriptRecentTest {
    private fun said(vararg texts: String) = TranscriptState(rows = texts.mapIndexed { index, text -> TranscriptRow.User(index + 1L, text) })

    @Test
    fun `rows stop once their text reaches the budget`() {
        val transcript = said("a", "bbbb", "cc", "ddd")

        assertEquals(transcript.rows.takeLast(2), transcript.recentRows(characters = 5, limit = 10))
    }

    @Test
    fun `the newest row is kept when it alone is over the budget`() {
        val transcript = said("short", "x".repeat(50))

        assertEquals(transcript.rows.takeLast(1), transcript.recentRows(characters = 10, limit = 10))
    }

    @Test
    fun `rows are capped at the limit and stay in order`() {
        val transcript = said(*Array(8) { "${it + 1}" })

        assertEquals(transcript.rows.takeLast(3), transcript.recentRows(characters = 1_000, limit = 3))
    }

    @Test
    fun `an empty conversation has no recent rows`() {
        assertTrue(TranscriptState().recentRows(characters = 100, limit = 5).isEmpty())
    }
}
