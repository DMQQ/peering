package pl.dmq.peering.session.notices

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.AgentStanding
import pl.dmq.peering.session.agent.ApprovalStatus
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.session.agent.TranscriptState
import pl.dmq.peering.wire.AgentPlanStep
import pl.dmq.peering.wire.AgentPlanStepStatus
import pl.dmq.peering.wire.AgentSessionInfo
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentToolCall

class AgentCardTrackerTest {
    private val tracker = AgentCardTracker()

    private fun chat(id: String, state: AgentSessionState, vararg rows: TranscriptRow) = AgentChatSession(
        info = AgentSessionInfo(id = id, agentID = "claude", title = "title $id", directory = "/a", state = state, lastIndex = 0, createdAt = 0.0),
        transcript = TranscriptState(rows = rows.toList()),
    )

    private val approval = TranscriptRow.Approval(1, "ap", AgentToolCall(id = "t", name = "bash", title = "Run", detail = "npm test"), null, ApprovalStatus.Pending)

    @Test
    fun theChatWaitingOnYouOutranksTheBusyOnesAndCountsThem() {
        val card = tracker.next(
            listOf(chat("busy", AgentSessionState.WORKING), chat("ask", AgentSessionState.AWAITING_APPROVAL, approval)),
            "h",
        )

        assertEquals("ask", card?.chatId)
        assertEquals("title ask", card?.title)
        assertEquals(AgentStanding.NeedsYou, card?.standing)
        assertEquals(1, card?.others)
        assertEquals("Running npm test", card?.ask)
    }

    @Test
    fun aFinishedChatStaysOnTheCardOnlyIfItWasSeenWorking() {
        assertNull(tracker.next(listOf(chat("a", AgentSessionState.IDLE)), "h"))

        tracker.next(listOf(chat("a", AgentSessionState.WORKING)), "h")
        val card = tracker.next(listOf(chat("a", AgentSessionState.IDLE)), "h")

        assertEquals(AgentStanding.Finished, card?.standing)
        assertEquals(0, card?.others)
        assertNull(card?.ask)
    }

    @Test
    fun thePlanIsShownUnlessAQuestionIsWaiting() {
        val plan = TranscriptRow.Plan(2, listOf(AgentPlanStep("a", AgentPlanStepStatus.COMPLETED), AgentPlanStep("b", AgentPlanStepStatus.IN_PROGRESS)))

        assertEquals("b", tracker.next(listOf(chat("a", AgentSessionState.WORKING, plan)), "h")?.plan?.step)
        assertNull(tracker.next(listOf(chat("a", AgentSessionState.AWAITING_APPROVAL, plan, approval)), "h")?.plan)
    }

    @Test
    fun noChatsMeansNoCard() {
        assertNull(tracker.next(emptyList(), "h"))
    }
}
