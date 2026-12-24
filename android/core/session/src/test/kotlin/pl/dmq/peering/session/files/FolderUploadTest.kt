package pl.dmq.peering.session.files

import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class FolderUploadTest {
    private class Node(
        override val name: String,
        override val isFolder: Boolean = false,
        override val bytes: Long = 1,
        private val inside: List<Node>? = emptyList(),
    ) : UploadNode {
        override val source: String = "content://$name"

        override fun children(): List<UploadNode> = inside ?: error("refused")
    }

    private val tree = Node(
        "Trip",
        isFolder = true,
        inside = listOf(
            Node("b.jpg"),
            Node("a", isFolder = true, inside = listOf(Node("c.txt"))),
            Node("locked", isFolder = true, inside = null),
            Node("huge.mov", bytes = TransferLimits.MAXIMUM_PHONE_UPLOAD_BYTES + 1L),
        ),
    )

    @Test
    fun aFolderComesBeforeWhatItHoldsAndNamesRunInOrder() {
        val entries = FolderWalk.entries(tree, "/Users/me")
        assertEquals(
            listOf("Trip", "Trip/a", "Trip/a/c.txt", "Trip/b.jpg", "Trip/huge.mov", "Trip/locked").map { "/Users/me/$it" },
            entries.map { it.path },
        )
    }

    @Test
    fun oneFailureDoesNotCostTheRestAndTheSummaryNamesIt() = runTest {
        val sent = mutableListOf<String>()
        val reports = mutableListOf<FolderUploadProgress>()
        FolderUploadRun.run(FolderWalk.entries(tree, "/x"), { true }, { sent += it.name; it.name != "c.txt" }, reports::add)
        assertEquals(listOf("Trip", "a", "c.txt", "b.jpg"), sent)
        assertEquals(FolderUploadProgress(1, 3, "huge.mov", listOf("c.txt", "huge.mov"), isRunning = false), reports.last())
    }

    @Test
    fun anEmptyFolderMakesNothing() = runTest {
        val sent = mutableListOf<String>()
        val reports = mutableListOf<FolderUploadProgress>()
        FolderUploadRun.run(FolderWalk.entries(Node("e", isFolder = true), "/x"), { true }, { sent += it.name; true }, reports::add)
        assertEquals(emptyList<String>(), sent)
        assertEquals(true, reports.single().isEmpty)
    }

    @Test
    fun aLostLinkCountsWhatIsLeftAsNotSent() = runTest {
        val reports = mutableListOf<FolderUploadProgress>()
        FolderUploadRun.run(FolderWalk.entries(tree, "/x"), { false }, { true }, reports::add)
        assertEquals(0, reports.last().sent)
        assertEquals(3, reports.last().failed.size)
    }

    @Test
    fun cancellingStopsTheRunAndReportsNothingMore() = runTest {
        val sent = mutableListOf<String>()
        val reports = mutableListOf<FolderUploadProgress>()
        var cancelled = false
        FolderUploadRun.run(FolderWalk.entries(tree, "/x"), { true }, { sent += it.name; cancelled = true; true }, reports::add) { cancelled }
        assertEquals(listOf("Trip"), sent)
        assertEquals(1, reports.size)
    }
}
