package pl.dmq.peering.feature.agents

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runTest
import org.junit.Test
import pl.dmq.peering.session.agent.AgentChatPhase
import pl.dmq.peering.session.agent.AgentExpiry
import pl.dmq.peering.session.agent.AgentPause
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.session.agent.TranscriptState
import pl.dmq.peering.wire.AgentSessionInfo
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentUsage

class ChatPresenterTest {
    private val usage = AgentUsage(
        contextUsedTokens = 70_000, contextWindowTokens = 200_000, inputTokens = 1, cachedTokens = 0, outputTokens = 2, limits = emptyList(),
    )

    private fun session(
        state: AgentSessionState = AgentSessionState.IDLE,
        rows: List<TranscriptRow> = listOf(TranscriptRow.User(1, "hi")),
        loaded: Boolean = true,
        withUsage: Boolean = true,
    ) = AgentChatSession(
        info = AgentSessionInfo(
            id = "A", agentID = "codex", title = "Fix", directory = "/work", state = state, lastIndex = 0,
            usage = usage.takeIf { withUsage }, createdAt = 0.0,
        ),
        transcript = TranscriptState(rows = rows),
        historyLoaded = loaded,
    )

    private fun presenter(port: FakeAgentsPort) = ChatPresenter(port, CoroutineScope(UnconfinedTestDispatcher()))

    private fun port(session: AgentChatSession) =
        FakeAgentsPort(AgentChatState(sessions = listOf(session), selectedSessionID = "A"))

    @Test
    fun theHeaderNamesTheChatAndItsAgent() {
        val ui = presenter(port(session())).ui.value
        assertEquals("Fix", ui.title)
        assertEquals("/work", ui.directory)
        assertEquals("Codex", ui.agentName)
    }

    @Test
    fun usageShowsAChipWhenTheCliReportedIt() {
        assertNotNull(presenter(port(session())).ui.value.chip)
    }

    @Test
    fun noChipWhenTheCliReportedNothing() {
        assertNull(presenter(port(session(withUsage = false))).ui.value.chip)
    }

    @Test
    fun theEmptyStateShowsOnceTheHistoryLoadedAndNothingWasSaid() {
        assertEquals(AgentChatPhase.EMPTY, presenter(port(session(rows = emptyList()))).ui.value.phase)
        assertEquals(AgentChatPhase.LOADING, presenter(port(session(rows = emptyList(), loaded = false))).ui.value.phase)
        assertEquals(AgentChatPhase.CONVERSATION, presenter(port(session())).ui.value.phase)
    }

    @Test
    fun aHistoryThatNeverArrivesIsGivenUpOn() = runTest {
        val presenter = ChatPresenter(port(session(rows = emptyList(), loaded = false)), backgroundScope)
        advanceTimeBy(AgentChatPhase.GIVE_UP_MILLIS + 1)
        assertEquals(AgentChatPhase.EMPTY, presenter.ui.value.phase)
    }

    @Test
    fun aStoppedChatIsReadOnlyUntilContinued() {
        val stopped = listOf(TranscriptRow.User(1, "hi"), TranscriptRow.Notice(2, AgentPause.NOTICE))
        val presenter = presenter(port(session(state = AgentSessionState.EXITED, rows = stopped)))
        assertEquals(ChatBottom.PAUSED, presenter.ui.value.bottom)
        presenter.continueChat()
        assertEquals(ChatBottom.COMPOSER, presenter.ui.value.bottom)
    }

    @Test
    fun anExpiredChatOffersANewOneInTheSameFolderWithARecap() {
        val port = port(session(rows = listOf(TranscriptRow.User(1, "fix it"), TranscriptRow.Failure(2, AgentExpiry.MESSAGE))))
        val presenter = presenter(port)
        assertEquals(ChatBottom.EXPIRED, presenter.ui.value.bottom)
        assertNotNull(presenter.continueInNewChat())
        assertEquals(listOf("start:codex:/work"), port.calls)
    }

    @Test
    fun endingTheOnlyChatLeavesTheScreenAndEndingOneOfTwoMovesOn() {
        val alone = port(session())
        assertTrue(presenter(alone).end())

        val two = FakeAgentsPort(
            AgentChatState(sessions = listOf(session(), session().let { it.copy(info = it.info.copy(id = "B")) }), selectedSessionID = "A"),
        )
        assertFalse(presenter(two).end())
        assertEquals(listOf("end:A", "select:B"), two.calls)
    }

    @Test
    fun aSuggestionIsSentAsAPrompt() {
        val port = port(session(rows = emptyList()))
        presenter(port).suggest("What does this project do?")
        assertEquals(listOf("prompt:A:What does this project do?"), port.calls)
    }

    @Test
    fun anEndedChatIsMarkedSo() {
        assertTrue(presenter(port(session(state = AgentSessionState.EXITED))).ui.value.ended)
        assertFalse(presenter(port(session())).ui.value.ended)
    }
}
