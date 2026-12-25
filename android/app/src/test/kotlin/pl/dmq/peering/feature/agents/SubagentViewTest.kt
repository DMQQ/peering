package pl.dmq.peering.feature.agents

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.agent.ApprovalStatus
import pl.dmq.peering.session.agent.ToolStatus
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.session.agent.TranscriptState
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentToolCall

class SubagentViewTest {
    @Test
    fun `a sub-agent takes its title from the task call that started it and shows what it did`() {
        val call = AgentToolCall(id = "task-1", name = "Task", title = "Task", detail = "Find the bug")
        val inner = TranscriptState(
            rows = listOf(TranscriptRow.AssistantText(1, "looking"), TranscriptRow.Approval(2, "ap", call, null, ApprovalStatus.Pending)),
            sessionState = AgentSessionState.WORKING,
        )
        val rows = listOf(
            TranscriptRow.ToolCall(1, call, ToolStatus.Running, null, truncated = false),
            TranscriptRow.Subagent(2, "task-1", inner),
        )

        val view = SubagentView.of(rows).single()

        assertEquals("task-1", view.callID)
        assertEquals("Find the bug", view.title)
        assertTrue(view.working)
        assertEquals(1, view.rows.size)
    }

    @Test
    fun `a sub-agent without its call has no title and one that finished is not working`() {
        val inner = TranscriptState(sessionState = AgentSessionState.IDLE)

        val view = SubagentView.of(listOf(TranscriptRow.Subagent(1, "gone", inner))).single()

        assertEquals(null, view.title)
        assertEquals(false, view.working)
    }
}
