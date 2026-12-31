package pl.dmq.peering.session.storage

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.agent.MemoryStore
import pl.dmq.peering.session.agent.PromptTemplateStore
import pl.dmq.peering.session.agent.PromptTemplates
import pl.dmq.peering.session.agent.changes.ReviewFilter
import pl.dmq.peering.session.agent.changes.ReviewFilterStore
import pl.dmq.peering.session.agent.changes.ReviewMarkStore
import pl.dmq.peering.session.agent.changes.ReviewMarks
import pl.dmq.peering.session.agent.guard.AgentGuardStore
import pl.dmq.peering.session.history.LastActivity
import pl.dmq.peering.session.history.LastActivityStore
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.hosts.PersistedHostDirectory
import pl.dmq.peering.session.screen.dock.DockLayoutStore
import pl.dmq.peering.wire.AgentSpendingCap

/** Each settings store's next write leaves a value it could not read where it can still be recovered. */
class SettingsKeepUnreadableValuesTest {
    private val store = MemoryStore()

    private fun assertKeptAside(key: String, write: () -> Unit) {
        store.write(key, DAMAGED)
        write()
        assertEquals(DAMAGED, store.read("$key.unreadable"))
    }

    @Test
    fun everyStoreKeepsWhatItCouldNotRead() {
        assertKeptAside("dockLayout") { DockLayoutStore(store).change { it.withShown(false, "a") } }
        assertKeptAside("agent_prompt_templates") { PromptTemplateStore(store).save(PromptTemplates().add("one", "1")) }
        assertKeptAside("agent_review_filter") { ReviewFilterStore(store).save(ReviewFilter(showsUntracked = false)) }
        assertKeptAside("agent_review_marks") { ReviewMarkStore(store).save(ReviewMarks()) }
        assertKeptAside("agent_spending_caps.mac") { AgentGuardStore(store).setCap("mac", "chat", AgentSpendingCap(costUSD = 5.0)) }
        assertKeptAside("agent_limit_warnings_given") { AgentGuardStore(store).recordGiven("w") }
        assertKeptAside("paired-host-names") { PersistedHostDirectory(store).remember("m", "Mac", SessionRecord.Path.LAN) }
        assertKeptAside("last-activity") { LastActivityStore(store).save(LastActivity(LastActivity.Kind.Chat, "c", "m", "t", 1)) }
    }

    @Test
    fun droppingTheCapsOfClosedChatsLeavesDamagedCapsWhereTheyAre() {
        store.write("agent_spending_caps.mac", DAMAGED)
        AgentGuardStore(store).keepCaps("mac", emptySet())
        assertEquals(DAMAGED, store.read("agent_spending_caps.mac"))
        assertNull(store.read("agent_spending_caps.mac.unreadable"))
    }

    @Test
    fun whatAnEarlierBuildStoredStillLoads() {
        store.write("dockLayout", """{"order":["b","a"],"hidden":["c"],"pinned":{"m":[{"bundleIdentifier":"x","title":"X"}]}}""")
        store.write("agent_limit_warnings_given", """["w1","w2"]""")
        store.write("paired-host-names", """{"m":{"name":"Studio","lastPath":"lan"}}""")

        assertEquals(listOf("b", "a"), DockLayoutStore(store).layout.value.order)
        assertEquals("X", DockLayoutStore(store).layout.value.pins("m").single().title)
        assertEquals(setOf("w1", "w2"), AgentGuardStore(store).givenWarnings)
        assertEquals("Studio", PersistedHostDirectory(store).known.value["m"]?.name)
    }

    private companion object {
        const val DAMAGED = """{"half":["""
    }
}
