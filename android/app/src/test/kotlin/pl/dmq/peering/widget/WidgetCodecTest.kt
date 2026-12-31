package pl.dmq.peering.widget

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.hosts.ComputerFrame

class WidgetCodecTest {
    @Test
    fun quickConnectSnapshotSurvivesARoundTrip() {
        val snapshot = QuickConnectSnapshot(
            computers = listOf(KnownComputer("a", "Desk \"main\""), KnownComputer("b", "Lapótop", frame = ComputerFrame.WindowsPc)),
            connectedId = "b",
            openIds = setOf("a", "b"),
        )
        assertEquals(snapshot, WidgetCodec.decodeQuickConnect(WidgetCodec.encode(snapshot)))
    }

    @Test
    fun agentsSnapshotSurvivesARoundTrip() {
        val snapshot = AgentsSnapshot(
            chats = listOf(
                AgentChatEntry("c1", "h1", "Fix build", "app", AgentChatTone.NEEDS_YOU, 100),
                AgentChatEntry("c2", null, "Docs", "site", AgentChatTone.FINISHED, 50),
                AgentChatEntry("c3", "h1", "Ship", "app", AgentChatTone.NEEDS_YOU, 60, activity = "npm test", planDone = 2, planTotal = 5),
            ),
            publishedAtSeconds = 200,
        )
        assertEquals(snapshot, WidgetCodec.decodeAgents(WidgetCodec.encode(snapshot)))
    }

    @Test
    fun anEntryWrittenBeforeActivityAndPlanStillReads() {
        val text = """{"publishedAt":5,"chats":[{"id":"x","tone":"NEEDS_YOU","title":"t","updatedAt":3}]}"""

        val chat = WidgetCodec.decodeAgents(text).chats.single()

        assertEquals(null, chat.activity)
        assertEquals(0, chat.planTotal)
    }

    @Test
    fun missingOrCorruptTextReadsAsEmpty() {
        assertEquals(QuickConnectSnapshot(), WidgetCodec.decodeQuickConnect(null))
        assertEquals(QuickConnectSnapshot(), WidgetCodec.decodeQuickConnect("{not json"))
        assertEquals(AgentsSnapshot(), WidgetCodec.decodeAgents("[1,2]"))
        assertEquals(AgentsSnapshot(), WidgetCodec.decodeAgents(""))
    }

    @Test
    fun anEntryWithAnUnknownToneOrNoIdIsSkipped() {
        val text = """{"publishedAt":5,"chats":[{"id":"x","tone":"SLEEPING"},{"title":"no id","tone":"WORKING"},{"id":"ok","tone":"WORKING"}]}"""
        val chats = WidgetCodec.decodeAgents(text).chats
        assertEquals(listOf("ok"), chats.map { it.id })
    }

    @Test
    fun anOlderSnapshotWithoutNewFieldsStillReads() {
        val decoded = WidgetCodec.decodeQuickConnect("""{"computers":[{"id":"a"}]}""")
        assertEquals(listOf(KnownComputer("a", "")), decoded.computers)
        assertEquals(null, decoded.connectedId)
    }
}
