package pl.dmq.peering.session.agent.changes

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.agent.MemoryStore
import pl.dmq.peering.wire.AgentChangeKind
import pl.dmq.peering.wire.AgentChangedFile

class ReviewFilterAndSendingTest {
    private fun file(path: String, kind: AgentChangeKind = AgentChangeKind.MODIFIED) =
        AgentChangedFile(path = path, kind = kind, added = 1, removed = 0)

    private val words = ReviewRejectionWords(
        "Fix these.", "Why:", "Files:", { "$it more." }, "Uncommented.", ReviewPromptWords("Comments.", "(removed)") { "$it left." },
    )

    @Test
    fun hiddenFoldersKindsAndPatternsAreLeftOut() {
        val filter = ReviewFilter().addingPattern(" node_modules ").toggling(AgentChangeKind.DELETED)
        assertFalse(filter.shows(file(".skills/a.md")))
        assertFalse(filter.shows(file("web/Node_Modules/x.js")))
        assertFalse(filter.shows(file("old.kt", AgentChangeKind.DELETED)))
        assertTrue(filter.shows(file("src/a.kt")))
        assertFalse(ReviewFilter(showsUntracked = false).shows(file("new.kt", AgentChangeKind.UNTRACKED)))
    }

    @Test
    fun aPatternIsAddedOnceWhateverItsCase() {
        assertEquals(listOf("Docs"), ReviewFilter().addingPattern("Docs").addingPattern("docs").addingPattern("  ").hiddenPatterns)
    }

    @Test
    fun aSavedFilterWithMissingFieldsKeepsTheirDefaults() {
        val store = MemoryStore()
        store.write("agent_review_filter", """{"showsUntracked":false}""")
        assertEquals(ReviewFilter(showsUntracked = false), ReviewFilterStore(store).load())
    }

    @Test
    fun aRejectionGivesEachOwningChatItsFilesAndItsComments() {
        val chats = listOf(
            ReviewChat("A", "one", listOf(ReviewComment(1, "a.kt", "wrong"), ReviewComment(2, "other.kt", "kept"))),
            ReviewChat("B", "two", emptyList()),
        )
        val plan = ReviewRejection.of(chats, setOf(ReviewTarget("A", "b.kt"), ReviewTarget("A", "a.kt")), " because ", words)
        val item = plan.items.single()
        assertEquals(setOf(1L), item.commentIds)
        assertEquals("Fix these.\n\nWhy: because\n\nFiles:\n- a.kt\n- b.kt\n\nComments.\n\na.kt\nwrong\n\nUncommented.", item.prompt)
    }

    @Test
    fun aLongFileListStopsShortAndSaysSo() {
        val selection = (1..400).map { ReviewTarget("A", "folder/${"x".repeat(60)}$it.kt") }.toSet()
        val prompt = ReviewRejection.of(listOf(ReviewChat("A", "one", emptyList())), selection, "", words).items.single().prompt
        assertTrue(prompt.toByteArray().size < 17 * 1024)
        assertTrue(prompt.contains(" more."))
    }

    @Test
    fun sendingAllSkipsChatsWithNothingToSay() {
        val plan = ReviewSendPlan.of(
            listOf(ReviewChat("A", "one", listOf(ReviewComment(1, "a.kt", "x"))), ReviewChat("B", "two", emptyList())),
            words.comments,
        )
        assertEquals(listOf("A"), plan.items.map { it.chatId })
        assertEquals(1, plan.commentCount)
    }
}
