package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentExpiryAndRecapTest {
    @Test
    fun aRefusedResumeNearTheEndIsExpiry() {
        val refusal = TranscriptRow.Failure(1, AgentExpiry.MESSAGE)
        val later = (2L..5L).map { TranscriptRow.Notice(it, "n") }
        assertTrue(AgentExpiry.isExpired(listOf(refusal) + later.take(3)))
        assertFalse(AgentExpiry.isExpired(listOf(refusal) + later))
        assertFalse(AgentExpiry.isExpired(listOf(TranscriptRow.Failure(1, "other"))))
    }

    @Test
    fun theRecapKeepsTheLastThreeExchangesAndCutsLongOnes() {
        val rows = (1..4).flatMap { turn ->
            listOf(TranscriptRow.User(turn * 2L, "ask $turn"), TranscriptRow.AssistantText(turn * 2L + 1, "answer $turn"))
        } + TranscriptRow.User(20, "y".repeat(500))
        val recap = AgentRecap.text(rows)!!
        assertEquals(
            "I am continuing a conversation that can no longer be reopened. This is where it left off.\n\n" +
                "I asked: ask 3\nYou answered: answer 3\n\n" +
                "I asked: ask 4\nYou answered: answer 4\n\n" +
                "I asked: ${"y".repeat(400)}…\n\n" +
                "Please carry on from here.",
            recap,
        )
    }

    @Test
    fun nothingAskedMeansNoRecap() {
        assertNull(AgentRecap.text(listOf(TranscriptRow.AssistantText(1, "hello"))))
    }
}
