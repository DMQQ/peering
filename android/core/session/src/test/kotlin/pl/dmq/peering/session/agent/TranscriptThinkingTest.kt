package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentStreamEvent
import pl.dmq.peering.wire.AgentStreamPayload

class TranscriptThinkingTest {
    private fun reduce(vararg payloads: AgentStreamPayload): TranscriptState =
        payloads.foldIndexed(TranscriptState()) { index, state, payload ->
            TranscriptReducer.reduce(state, AgentStreamEvent(index + 1L, payload))
        }

    @Test
    fun blocksInARowReadAsOneTrainOfThought() {
        val state = reduce(AgentStreamPayload.Thinking("first"), AgentStreamPayload.Thinking("second"))

        assertEquals(listOf<TranscriptRow>(TranscriptRow.Thinking(1, "first\n\nsecond")), state.rows)
        assertEquals(AgentSessionState.WORKING, state.sessionState)
    }

    @Test
    fun aRowInBetweenStartsANewOne() {
        val state = reduce(AgentStreamPayload.Thinking("first"), AgentStreamPayload.Notice("n"), AgentStreamPayload.Thinking("second"))

        assertEquals(listOf("first", "second"), state.rows.filterIsInstance<TranscriptRow.Thinking>().map { it.text })
    }

    @Test
    fun aSubagentsReasoningIsKeptInItsOwnConversation() {
        val state = reduce(AgentStreamPayload.Child("task", AgentStreamPayload.Thinking("inside")))

        val subagent = state.rows.single() as TranscriptRow.Subagent
        assertEquals("inside", (subagent.transcript.rows.single() as TranscriptRow.Thinking).text)
    }
}
