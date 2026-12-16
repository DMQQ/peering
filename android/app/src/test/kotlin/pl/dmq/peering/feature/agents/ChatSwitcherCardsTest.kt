package pl.dmq.peering.feature.agents

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.session.agent.ToolStatus
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.session.agent.TranscriptState
import pl.dmq.peering.wire.AgentSessionInfo
import pl.dmq.peering.wire.AgentSessionState
import pl.dmq.peering.wire.AgentToolCall

class ChatSwitcherCardsTest {
    private fun session(id: String, state: AgentSessionState = AgentSessionState.IDLE, rows: List<TranscriptRow> = emptyList()) =
        AgentChatSession(
            info = AgentSessionInfo(id = id, agentID = "claude", title = "chat $id", directory = "/d", state = state, lastIndex = 0, createdAt = 0.0),
            transcript = TranscriptState(rows = rows),
        )

    private fun chats(vararg ids: String, selected: String = ids.first()) =
        AgentChatState(sessions = ids.map { session(it) }, selectedSessionID = selected)

    @Test
    fun cardsFollowTheOrderAPersonChoseAndANewChatLandsAtTheEnd() {
        val cards = SwitcherCard.of(chats("A", "B", "C"), order = listOf("C", "A"))

        assertEquals(listOf("C", "A", "B"), cards.map { it.id })
    }

    @Test
    fun theTabStripAndTheGridAgreeOnTheOrder() {
        val state = chats("A", "B", "C")
        val order = listOf("B", "C", "A")

        assertEquals(ChatTab.of(state, order).map { it.id }, SwitcherCard.of(state, order).map { it.id })
    }

    @Test
    fun theSelectedChatAndAChatWaitingOnYouAreMarked() {
        val state = AgentChatState(
            sessions = listOf(session("A"), session("B", AgentSessionState.AWAITING_APPROVAL)),
            selectedSessionID = "B",
        )

        val cards = SwitcherCard.of(state, emptyList())

        assertEquals(listOf(false, true), cards.map { it.selected })
        assertEquals(listOf(false, true), cards.map { it.waitsOnYou })
    }

    @Test
    fun aCardShowsTheEndOfItsConversationAsPlainLines() {
        val call = AgentToolCall(id = "t", name = "Bash", title = "Run tests")
        val rows = listOf(
            TranscriptRow.User(1, "fix the **build**"),
            TranscriptRow.ToolCall(2, call, ToolStatus.Ok, null, truncated = false),
            TranscriptRow.AssistantText(3, "Done.\n\n```kotlin\nval x = 1\n```"),
            TranscriptRow.Plan(4, emptyList()),
        )

        val lines = rows.miniatureLines()

        assertEquals(
            listOf(
                MiniatureLine(MiniatureKind.USER, "fix the build"),
                MiniatureLine(MiniatureKind.TOOL, "Run tests"),
                MiniatureLine(MiniatureKind.REPLY, "Done. kotlin val x = 1"),
            ),
            lines,
        )
    }

    @Test
    fun aLongReplyIsCutAndAnEmptyOneIsLeftOut() {
        val lines = listOf(TranscriptRow.AssistantText(1, "x".repeat(1_000)), TranscriptRow.AssistantText(2, "```\n```")).miniatureLines()

        assertEquals(1, lines.size)
        assertEquals(240, lines.single().text.length)
    }

    @Test
    fun aChatWithNoConversationYetHasAnEmptyCard() {
        assertTrue(SwitcherCard.of(chats("A"), emptyList()).single().lines.isEmpty())
    }

    @Test
    fun aCardOnlyReadsTheRecentRows() {
        val rows = (1..40).map { TranscriptRow.User(it.toLong(), "message $it ".repeat(20)) }
        val state = AgentChatState(sessions = listOf(session("A").copy(transcript = TranscriptState(rows = rows))), selectedSessionID = "A")

        val lines = SwitcherCard.of(state, emptyList()).single().lines

        assertTrue(lines.size < 10)
        assertTrue(lines.last().text.startsWith("message 40"))
    }
}
