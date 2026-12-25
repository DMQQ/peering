package pl.dmq.peering.session.agent.changes

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.agent.ToolStatus
import pl.dmq.peering.session.agent.TranscriptRow
import pl.dmq.peering.wire.AgentChangeKind
import pl.dmq.peering.wire.AgentChangedFile
import pl.dmq.peering.wire.AgentChangesReport
import pl.dmq.peering.wire.AgentToolCall

class ChangeOverviewTest {
    private val report = AgentChangesReport(
        isRepository = true,
        files = listOf(AgentChangedFile("src/a.kt", AgentChangeKind.MODIFIED, 2, 1)),
        paths = listOf("src/a.kt", "src/b.kt", "README.md", ".build/x"),
    )

    private fun tool(path: String, status: ToolStatus = ToolStatus.Ok, diff: String? = null) = TranscriptRow.ToolCall(
        1, AgentToolCall(id = path, name = "Edit", title = "Edit", filePath = path, diff = diff), status, null, false,
    )

    @Test
    fun editsOfRefusedCallsAndOutsideFilesAreLeftOut() {
        val rows = listOf(tool("/work/a.kt"), tool("/work/no.kt", ToolStatus.Denied), tool("/elsewhere/b.kt"))
        assertEquals(listOf("a.kt"), FileEdits.of(rows, "/work").map { it.path })
    }

    @Test
    fun aFileOnlyTheTranscriptKnowsIsListedWithItsOwnCounts() {
        val overview = ChangeOverview.of(report, listOf(FileEdit("gen/c.txt", "@@ -1 +1,2 @@\n-x\n+y\n+z")))
        val own = overview.entries.first { it.path == "gen/c.txt" }
        assertEquals(listOf(null, 2, 1), listOf(own.kind, own.added, own.removed))
    }

    @Test
    fun theAgentRuleHidesWhatTheAgentDidNotTouch() {
        val overview = ChangeOverview.of(report, emptyList(), ReviewFilter(onlyAgentEdited = true))
        assertTrue(overview.entries.isEmpty())
        assertEquals(1, overview.hiddenCount)
        assertTrue(overview.tree.rows(emptySet()).isEmpty())
    }

    @Test
    fun theTreePutsFoldersFirstAndCountsChangesBeneathThem() {
        val tree = ChangeOverview.of(report, emptyList()).tree
        assertEquals(setOf("src"), tree.foldersWithChanges)
        val rows = tree.rows(tree.foldersWithChanges)
        assertEquals(listOf("src", "src/a.kt", "src/b.kt", "README.md"), rows.map { it.path })
        assertEquals(listOf(1, 1, 0, 0), rows.map { it.changedCount })
    }

    @Test
    fun aHiddenFileIsCommittedOnlyOnceTicked() {
        val file = report.files.single()
        val start = CommitSelection()
        assertTrue(start.chosen(report.files) { true }.isEmpty())
        assertEquals(listOf(file), start.toggle(file, hidden = true).chosen(report.files) { true })
    }
}
