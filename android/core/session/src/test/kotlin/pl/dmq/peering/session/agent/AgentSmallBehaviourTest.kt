package pl.dmq.peering.session.agent

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentRequest
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentStreamEvent
import pl.dmq.peering.wire.AgentStreamPayload
import pl.dmq.peering.wire.AgentToolCall

class AgentSmallBehaviourTest {
    @Test
    fun leavingAnEmptyLoadedChatClosesIt() {
        val fixture = AgentChatFixture()
        fixture.chat.closeIfUnused("A")
        assertEquals(listOf<AgentRequest>(AgentRequest.Close("A")), fixture.sent)
    }

    @Test
    fun leavingAChatWithSomethingSaidOrWaitingKeepsIt() {
        val talked = AgentChatFixture(AgentStreamPayload.UserPrompt("hi"))
        talked.chat.closeIfUnused("A")
        assertEquals(emptyList<AgentRequest>(), talked.sent)

        val waiting = AgentChatFixture()
        waiting.chat.onEvent(AgentEvent.QueueChanged("A", listOf("later")))
        waiting.chat.closeIfUnused("A")
        assertEquals(emptyList<AgentRequest>(), waiting.sent)
    }

    @Test
    fun endingPausesAConversationAndClosesAnEmptyOrWorkingChat() {
        val talked = AgentChatFixture(AgentStreamPayload.UserPrompt("hi"))
        talked.chat.end("A")
        assertEquals(listOf<AgentRequest>(AgentRequest.Pause("A")), talked.sent)

        val empty = AgentChatFixture()
        empty.chat.end("A")
        assertEquals(listOf<AgentRequest>(AgentRequest.Close("A")), empty.sent)

        val working = AgentChatFixture(
            AgentStreamPayload.UserPrompt("hi"),
            AgentStreamPayload.TurnStarted,
        )
        working.chat.end("A")
        assertEquals(listOf<AgentRequest>(AgentRequest.Close("A")), working.sent)
    }

    @Test
    fun aPlanIsApprovedOnlyWhileItWaits() {
        val call = AgentToolCall(id = "p", name = "ExitPlanMode", title = "Plan")
        val fixture = AgentChatFixture(AgentStreamPayload.ApprovalRequested("ask", call, reason = null))
        fixture.chat.approvePlan("A", "gone", acceptEditsForTurn = false)
        fixture.chat.approvePlan("A", "ask", acceptEditsForTurn = true)
        assertEquals(listOf<AgentRequest>(AgentRequest.ApprovePlan("A", "ask", true)), fixture.sent)
    }

    @Test
    fun aPeekedConversationIsReadFromItsEvents() {
        val fixture = AgentChatFixture()
        fixture.chat.peek("cli")
        assertEquals(listOf<AgentRequest>(AgentRequest.PeekResumable("cli")), fixture.sent)
        val events = listOf(AgentStreamEvent(1, AgentStreamPayload.UserPrompt("hi")))
        fixture.chat.onEvent(AgentEvent.ResumablePeek("cli", events))
        assertEquals(listOf("hi"), fixture.chat.peeks.value["cli"]!!.rows.map { (it as TranscriptRow.User).text })
    }

    @Test
    fun aChatStillLoadingGivesUpAsEmpty() {
        assertEquals(AgentChatPhase.LOADING, AgentChatPhase.of(true, isLoaded = false, gaveUpLoading = false))
        assertEquals(AgentChatPhase.EMPTY, AgentChatPhase.of(true, isLoaded = false, gaveUpLoading = true))
        assertEquals(AgentChatPhase.CONVERSATION, AgentChatPhase.of(false, isLoaded = false, gaveUpLoading = true))
    }
}
