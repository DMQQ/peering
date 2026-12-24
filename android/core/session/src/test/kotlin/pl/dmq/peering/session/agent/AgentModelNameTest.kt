package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentModelNameTest {
    @Test
    fun theVendorAndDateAreStrippedAndTheVersionDotted() {
        assertEquals("opus-4.1", AgentModelName.short("claude-opus-4-1-20250805"))
        assertEquals("sonnet-5.5", AgentModelName.short("claude-sonnet-5-5"))
        assertEquals("gpt-5-codex", AgentModelName.short("gpt-5-codex"))
    }

    @Test
    fun claudeOffersItsOwnIdsAndCodexTheComputers() {
        assertEquals("claude-fable-5-1", AgentModelName.suggestions("claude", listOf("x")).first())
        assertEquals(listOf("x"), AgentModelName.suggestions("codex", listOf("x")))
        assertFalse(AgentModelName.offersPicker("gemini"))
    }

    @Test
    fun aDatedNameIsStillItsAlias() {
        assertTrue(AgentModelName.isCurrent("claude-haiku-4-5", "claude-haiku-4-5-20250101"))
        assertFalse(AgentModelName.isCurrent("claude-haiku-4-5", null))
    }
}
