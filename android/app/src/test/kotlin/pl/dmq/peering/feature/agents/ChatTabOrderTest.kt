package pl.dmq.peering.feature.agents

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.AgentChatState
import pl.dmq.peering.wire.AgentSessionInfo
import pl.dmq.peering.wire.AgentSessionState

class ChatTabOrderTest {
    @Test
    fun anOrderIsKeptForTheMacItWasMadeOn() {
        val store = InMemoryFolderRecentsStore()
        ChatTabOrder(store, "mac-1").remember(listOf("B", "A"))

        assertEquals(listOf("B", "A", "C"), ChatTabOrder(store, "mac-1").applied(listOf("A", "B", "C")))
        assertEquals(listOf("A", "B", "C"), ChatTabOrder(store, "mac-2").applied(listOf("A", "B", "C")))
    }

    @Test
    fun theOrderDoesNotShareAKeyWithTheFolderRecents() {
        val store = InMemoryFolderRecentsStore()
        ChatTabOrder(store, "mac-1").remember(listOf("B", "A"))

        assertEquals(emptyList<String>(), store.load("mac-1"))
    }

    @Test
    fun aChatThatWasClosedDropsOutOfTheAppliedOrder() {
        val order = ChatTabOrder(InMemoryFolderRecentsStore(), "mac-1")
        order.remember(listOf("C", "B", "A"))

        assertEquals(listOf("C", "A"), order.applied(listOf("A", "C")))
    }

    @Test
    fun rememberingTheSameOrderWritesNothingAgain() {
        val store = object : FolderRecentsStore {
            var saves = 0
            override fun load(hostID: String): List<String> = emptyList()
            override fun save(hostID: String, paths: List<String>) {
                saves++
            }
        }
        val order = ChatTabOrder(store, "mac-1")
        order.remember(listOf("A", "B"))
        order.remember(listOf("A", "B"))

        assertEquals(1, store.saves)
    }

    @Test
    fun theTabStripFollowsTheRememberedOrder() {
        fun session(id: String) = AgentChatSession(
            AgentSessionInfo(id = id, agentID = "claude", title = id, directory = "/d", state = AgentSessionState.IDLE, lastIndex = 0, createdAt = 0.0),
        )
        val chats = AgentChatState(sessions = listOf(session("A"), session("B"), session("C")), selectedSessionID = "A")

        assertEquals(listOf("C", "A", "B"), ChatTab.of(chats, listOf("C")).map { it.id })
        assertEquals(listOf("A", "B", "C"), ChatTab.of(chats).map { it.id })
    }

    @Test
    fun theHubListsChatsInTheSameOrder() {
        fun card(id: String) = SessionCard(id, "claude", id, "/d", SessionCardState.IDLE, 0, 0, "Claude")

        assertEquals(listOf("B", "A", "C"), orderedLike(listOf(card("A"), card("B"), card("C")), listOf("B", "A")).map { it.id })
    }
}
