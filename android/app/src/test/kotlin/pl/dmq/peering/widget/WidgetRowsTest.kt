package pl.dmq.peering.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.ApprovalStatus
import pl.dmq.peering.session.agent.ToolStatus
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.session.agent.TranscriptState
import pl.dmq.peering.wire.AgentPlanStep
import pl.dmq.peering.wire.AgentPlanStepStatus
import pl.dmq.peering.wire.AgentSessionInfo
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentToolCall

class WidgetRowsTest {
    @Test
    fun theHeightPicksHowManyRowsAndWhetherTheyCarryTheAsk() {
        assertEquals(2, WidgetRows.count(110))
        assertFalse(WidgetRows.showsActivity(219))
        assertEquals(3, WidgetRows.count(220))
        assertTrue(WidgetRows.showsActivity(220))
        assertEquals(4, WidgetRows.count(280))
    }

    @Test
    fun aChatsActivityLineIsShownOnlyWhileItIsLiveAndWaitingOrWorking() {
        val waiting = AgentChatEntry("c", "h", "t", "f", AgentChatTone.NEEDS_YOU, 0, activity = "npm test")
        assertEquals("npm test", WidgetRows.activityLine(waiting, stale = false))
        assertNull(WidgetRows.activityLine(waiting, stale = true))
        assertNull(WidgetRows.activityLine(waiting.copy(tone = AgentChatTone.FINISHED), stale = false))
        assertNull(WidgetRows.activityLine(waiting.copy(activity = "  "), stale = false))
        assertEquals("npm test", WidgetRows.activityLine(waiting.copy(tone = AgentChatTone.WORKING), stale = false))
    }

    @Test
    fun theExtraChatCountIsAPlainNumberAndAbsentWhenNoneAreLeft() {
        assertEquals("+3", WidgetRows.extra(total = 5, shown = 2))
        assertNull(WidgetRows.extra(total = 2, shown = 2))
        assertNull(WidgetRows.extra(total = 1, shown = 2))
    }

    @Test
    fun theLocationNamesTheComputerOnlyWhenThereIsAChoice() {
        val chat = AgentChatEntry("c", "b", "t", "app", AgentChatTone.NEEDS_YOU, 0)
        val two = listOf(KnownComputer("a", "Desk"), KnownComputer("b", "Laptop"))
        assertEquals("Laptop", WidgetRows.computerName(chat, two))
        assertNull(WidgetRows.computerName(chat, two.take(1)))
        assertNull(WidgetRows.computerName(chat.copy(hostId = null), two))
        assertEquals("Laptop · app", WidgetRows.location("Laptop", "app"))
        assertEquals("app", WidgetRows.location(null, "app"))
        assertEquals("", WidgetRows.location(null, ""))
    }

    @Test
    fun planSegmentsFillInProportionAndAreCapped() {
        assertEquals(emptyList<Boolean>(), WidgetRows.segments(0, 0))
        assertEquals(listOf(true, true, false, false, false), WidgetRows.segments(2, 5))
        assertEquals(8, WidgetRows.segments(10, 20).size)
        assertEquals(4, WidgetRows.segments(10, 20).count { it })
        assertEquals(List(3) { true }, WidgetRows.segments(9, 3))
    }

    @Test
    fun theStatusNamesTheHeadlineComputerAndCountsOnlyItsChats() {
        val quick = QuickConnectSnapshot(listOf(KnownComputer("a", "Desk"), KnownComputer("b", "Laptop")), connectedId = "b")
        val agents = AgentsSnapshot(
            listOf(
                AgentChatEntry("1", "b", "x", "f", AgentChatTone.NEEDS_YOU, 0),
                AgentChatEntry("2", "b", "y", "f", AgentChatTone.WORKING, 0),
                AgentChatEntry("3", "b", "z", "f", AgentChatTone.WORKING, 0),
                AgentChatEntry("4", "a", "w", "f", AgentChatTone.NEEDS_YOU, 0),
            ),
        )

        val model = MacStatusModel.of(quick, agents)

        assertEquals("Laptop", model.name)
        assertEquals(ComputerPresence.CONNECTED, model.presence)
        assertEquals(1, model.waitingChats)
        assertEquals(2, model.workingChats)
        assertTrue(model.opensSession)
    }

    @Test
    fun noComputerPairedLeavesAnEmptyStatus() {
        val model = MacStatusModel.of(QuickConnectSnapshot(), AgentsSnapshot())

        assertNull(model.name)
        assertNull(model.presence)
        assertFalse(model.opensSession)
    }
}

class AgentActivityTextTest {
    private fun call(name: String = "Bash", title: String = "Run", detail: String? = null, filePath: String? = null) =
        AgentToolCall(id = "t", name = name, title = title, detail = detail, filePath = filePath)

    private fun session(vararg rows: TranscriptRow, state: AgentSessionState = AgentSessionState.WORKING) = AgentChatSession(
        info = AgentSessionInfo(id = "S", agentID = "claude", title = "T", directory = "/a/app", state = state, lastIndex = 0, createdAt = 0.0),
        transcript = TranscriptState(rows = rows.toList()),
    )

    private fun approval(call: AgentToolCall, id: Long = 1) = TranscriptRow.Approval(id, "ap$id", call, null, ApprovalStatus.Pending)

    @Test
    fun theAskIsTheCommandOfTheFirstOpenApproval() {
        val chat = session(approval(call(detail = "npm test\nthen more")), state = AgentSessionState.AWAITING_APPROVAL)

        assertEquals("npm test", AgentActivityText.ask(chat))
    }

    @Test
    fun aFileChangeNamesTheFileAndALongCommandIsCut() {
        assertEquals("Main.kt", AgentActivityText.describe(call(name = "Edit", filePath = "/src/app/Main.kt")))
        val long = AgentActivityText.describe(call(detail = "x".repeat(200)))!!
        assertEquals(56, long.length)
        assertTrue(long.endsWith("…"))
        assertEquals("Run", AgentActivityText.describe(call()))
    }

    @Test
    fun nothingAskedMeansNoAsk() {
        assertNull(AgentActivityText.ask(session()))
    }

    @Test
    fun theRunningToolIsWhatAWorkingChatIsDoing() {
        val running = TranscriptRow.ToolCall(2, call(detail = "gradle build"), ToolStatus.Running, null, false)
        val earlier = TranscriptRow.ToolCall(1, call(detail = "ls"), ToolStatus.Running, null, false)

        assertEquals("gradle build", AgentActivityText.running(session(earlier, running)))
        assertNull(AgentActivityText.running(session()))
    }

    @Test
    fun theNewestPlanCountsItsCompletedSteps() {
        val old = TranscriptRow.Plan(1, listOf(AgentPlanStep("a", AgentPlanStepStatus.COMPLETED)))
        val current = TranscriptRow.Plan(
            2,
            listOf(
                AgentPlanStep("a", AgentPlanStepStatus.COMPLETED),
                AgentPlanStep("b", AgentPlanStepStatus.IN_PROGRESS),
                AgentPlanStep("c", AgentPlanStepStatus.PENDING),
            ),
        )

        assertEquals(1 to 3, AgentActivityText.plan(session(old, current)))
        assertEquals(0 to 0, AgentActivityText.plan(session()))
    }

    @Test
    fun theEntryCarriesTheAskAndThePlan() {
        val plan = TranscriptRow.Plan(2, listOf(AgentPlanStep("a", AgentPlanStepStatus.COMPLETED), AgentPlanStep("b", AgentPlanStepStatus.PENDING)))
        val chat = session(plan, approval(call(detail = "rm -rf build")), state = AgentSessionState.AWAITING_APPROVAL)

        val entry = AgentChatEntries.from("h", listOf(chat), 5).single()

        assertEquals("rm -rf build", entry.activity)
        assertEquals(1, entry.planDone)
        assertEquals(2, entry.planTotal)
        assertTrue(entry.hasUnfinishedPlan)
    }
}
