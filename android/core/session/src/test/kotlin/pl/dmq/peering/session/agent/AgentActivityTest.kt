package pl.dmq.peering.session.agent

import org.junit.Test
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import pl.dmq.peering.wire.AgentPlanStep
import pl.dmq.peering.wire.AgentPlanStepStatus
import pl.dmq.peering.wire.AgentSessionInfo
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentToolCall

class AgentActivityTest {
    private fun call(name: String = "Bash", title: String = "Run", detail: String? = null, filePath: String? = null) =
        AgentToolCall(id = "t", name = name, title = title, detail = detail, filePath = filePath)

    private fun session(vararg rows: TranscriptRow, state: AgentSessionState = AgentSessionState.WORKING) = AgentChatSession(
        info = AgentSessionInfo(id = "S", agentID = "claude", title = "T", directory = "/a/app", state = state, lastIndex = 0, createdAt = 0.0),
        transcript = TranscriptState(rows = rows.toList()),
    )

    private fun running(call: AgentToolCall, id: Long = 1) = TranscriptRow.ToolCall(id, call, ToolStatus.Running, null, false)

    private fun approval(call: AgentToolCall) = TranscriptRow.Approval(1, "ap", call, null, ApprovalStatus.Pending)

    @Test
    fun aChatWaitingSaysWhatItIsWaitingToDo() {
        val chat = session(approval(call(detail = "npm test\nthen more")), state = AgentSessionState.AWAITING_APPROVAL)

        assertEquals("Waiting to running npm test", AgentActivity.line(chat))
        assertEquals("Running npm test", AgentActivity.ask(AgentActivity.line(chat)))
    }

    @Test
    fun aRunningToolIsNamedByWhatItDoes() {
        assertEquals("Editing Main.kt", AgentActivity.line(session(running(call(name = "Edit", filePath = "/src/app/Main.kt")))))
        assertEquals("Running a command", AgentActivity.line(session(running(call()))))
        assertEquals("Updating the plan", AgentActivity.line(session(running(call(name = "TodoWrite")))))
        assertEquals("Deploy prod", AgentActivity.line(session(running(call(name = "mcp", title = "Deploy", detail = "prod")))))
    }

    @Test
    fun aLongObjectIsCut() {
        val line = AgentActivity.line(session(running(call(detail = "x".repeat(200)))))

        assertEquals("Running " + "x".repeat(55) + "…", line)
    }

    @Test
    fun withNoToolRunningItIsWritingOrThinking() {
        assertEquals("Writing a reply", AgentActivity.line(session(TranscriptRow.AssistantText(1, "hi"))))
        assertEquals("Thinking", AgentActivity.line(session(TranscriptRow.User(1, "go"))))
        assertEquals("Thinking", AgentActivity.line(session()))
    }

    @Test
    fun aChatThatIsNotBusySaysNothing() {
        assertNull(AgentActivity.line(session(TranscriptRow.AssistantText(1, "done"), state = AgentSessionState.IDLE)))
        assertNull(AgentActivity.line(session(state = AgentSessionState.AWAITING_APPROVAL)))
    }

    @Test
    fun theNewestPlanSaysWhichStepIsInHand() {
        val old = TranscriptRow.Plan(1, listOf(AgentPlanStep("a", AgentPlanStepStatus.COMPLETED)))
        val current = TranscriptRow.Plan(
            2,
            listOf(
                AgentPlanStep("a", AgentPlanStepStatus.COMPLETED),
                AgentPlanStep("b", AgentPlanStepStatus.PENDING),
                AgentPlanStep("c", AgentPlanStepStatus.IN_PROGRESS),
            ),
        )

        assertEquals(AgentPlanProgress(done = 1, total = 3, stepNumber = 3, step = "c"), AgentActivity.plan(session(old, current)))
        assertNull(AgentActivity.plan(session()))
    }
}
