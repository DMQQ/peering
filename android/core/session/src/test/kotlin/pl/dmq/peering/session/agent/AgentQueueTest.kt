package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentRequest
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentStreamEvent
import pl.dmq.peering.wire.AgentStreamPayload
import pl.dmq.peering.wire.AgentTurnSummary

class AgentQueueTest {
    @Test
    fun aMessageSentDuringATurnGoesToTheComputerToQueue() {
        val fixture = AgentChatFixture(state = AgentSessionState.WORKING)
        fixture.chat.prompt("  then lint  ")
        assertEquals(listOf<AgentRequest>(AgentRequest.Queue("A", "then lint")), fixture.sent)
    }

    @Test
    fun theListIsTheComputersAndAFinishedTurnSendsNothingAgain() {
        val fixture = AgentChatFixture(state = AgentSessionState.WORKING)
        fixture.chat.prompt("then lint")
        fixture.chat.onEvent(AgentEvent.QueueChanged("A", listOf("then lint")))
        assertEquals(listOf("then lint"), fixture.chat.state.value.queuedPrompts)
        fixture.sent.clear()

        val finished = AgentStreamPayload.TurnFinished(AgentTurnSummary(ok = true, stopped = false))
        fixture.chat.onEvent(AgentEvent.Stream("A", AgentStreamEvent(1, finished)))

        assertEquals(emptyList<AgentRequest>(), fixture.sent)
    }

    @Test
    fun removingAQueuedMessageNamesItsPlaceAndText() {
        val fixture = AgentChatFixture()
        fixture.chat.onEvent(AgentEvent.QueueChanged("A", listOf("one", "two")))
        fixture.chat.unqueue("A", 1)
        fixture.chat.unqueue("A", 5)
        assertEquals(listOf<AgentRequest>(AgentRequest.Unqueue("A", 1, "two")), fixture.sent)
        assertEquals(listOf("one"), fixture.chat.state.value.queuedPrompts)
    }

    @Test
    fun aMessageTooLongForTheWireIsNotSentAndSaysSo() {
        val fixture = AgentChatFixture()
        fixture.chat.prompt("x".repeat(70_000))
        assertEquals(emptyList<AgentRequest>(), fixture.sent)
        assertTrue(fixture.chat.state.value.selected!!.promptTooLong)
        assertEquals(AgentSessionState.IDLE, fixture.chat.state.value.selected!!.state)

        fixture.chat.prompt("short")
        assertFalse(fixture.chat.state.value.selected!!.promptTooLong)
    }

    @Test
    fun aMessageToAnIdleChatShowsItWorkingAtOnce() {
        val fixture = AgentChatFixture()
        fixture.chat.prompt("go")
        assertEquals(AgentSessionState.WORKING, fixture.chat.state.value.selected!!.state)
    }
}
