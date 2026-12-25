package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentCitationTest {
    @Test
    fun blankLinesInsideStayPartOfTheQuote() {
        assertEquals("> a\n>\n> b\n\nx", AgentCitation.message("a\n\nb", "x"))
    }

    @Test
    fun aLongPassageIsClipped() {
        val clipped = AgentCitation.clipped("x".repeat(5_000))
        assertTrue(clipped.length < 1_300)
        assertTrue(clipped.endsWith("…"))
    }

    @Test
    fun aMessageCarriesTheQuoteAboveTheReply() {
        assertEquals("> one\n> two\n\nwhy?", AgentCitation.message("one\ntwo", "why?"))
    }

    @Test
    fun aMessageWithoutAPassageIsJustTheReply() {
        assertEquals("why?", AgentCitation.message("  ", "why?"))
    }

    @Test
    fun aMessageSplitsBackIntoQuoteAndReply() {
        val split = AgentCitation.split(AgentCitation.message("a\n\nb", "why?"))
        assertEquals("a\n\nb", split.quote)
        assertEquals("why?", split.body)
    }

    @Test
    fun aQuoteAtTheFootFromAnEarlierVersionIsFoundToo() {
        val split = AgentCitation.split("why?\n\n> one\n> two\n\n")
        assertEquals("one\ntwo", split.quote)
        assertEquals("why?", split.body)
    }

    @Test
    fun aPlainMessageHasNoQuote() {
        val split = AgentCitation.split("a > b is true")
        assertNull(split.quote)
        assertEquals("a > b is true", split.body)
    }

    @Test
    fun aQuoteInTheMiddleIsLeftAlone() {
        assertNull(AgentCitation.split("before\n> middle\nafter").quote)
    }
}
