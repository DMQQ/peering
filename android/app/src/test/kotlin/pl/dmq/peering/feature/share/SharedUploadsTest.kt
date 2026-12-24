package pl.dmq.peering.feature.share

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class SharedUploadsTest {
    @get:Rule
    val temporary = TemporaryFolder()

    private fun uploads(content: SharedContent): SharedUploads {
        val staging = SharedStaging(File(temporary.root, "incoming"), content, { "content://staged/${it.name}" }, 1_000, 10_000)
        return SharedUploads(staging, CoroutineScope(Job() + Dispatchers.Unconfined), Dispatchers.Unconfined)
    }

    private val documents = FakeSharedContent(
        documents = mapOf("a" to "one".toByteArray(), "b" to "two".toByteArray(), "c" to "three".toByteArray(), "big" to ByteArray(5_000)),
        names = mapOf("a" to "a.txt", "b" to "b.txt", "c" to "c.txt", "big" to "big.bin"),
    )

    private fun stagedFiles(): List<File> = File(temporary.root, "incoming").walkTopDown().filter { it.isFile }.toList()

    @Test
    fun aSecondShareJoinsTheFirstWithoutRepeats() {
        val uploads = uploads(documents)
        uploads.receive(listOf("a", "b"))
        uploads.receive(listOf("b", "c"))

        assertEquals(listOf("a.txt", "b.txt", "c.txt"), uploads.state.value.staged.map { it.name })
    }

    @Test
    fun anEmptyShareChangesNothing() {
        val uploads = uploads(documents)
        uploads.receive(listOf("a"))
        uploads.receive(emptyList())

        assertEquals(1, uploads.state.value.waiting)
    }

    @Test
    fun theDocumentsAreOnDiskAsSoonAsTheyArriveSoTheSendersGrantCanLapse() {
        val uploads = uploads(documents)
        uploads.receive(listOf("a"))

        assertEquals(listOf("a.txt"), stagedFiles().map { it.name })
        assertEquals(listOf("content://staged/a.txt"), uploads.state.value.sources)
    }

    @Test
    fun aRefusedDocumentIsReportedAndTheRestStayWaiting() {
        val uploads = uploads(documents)
        uploads.receive(listOf("big", "a"))

        val state = uploads.state.value
        assertEquals(listOf("a.txt"), state.staged.map { it.name })
        assertEquals(listOf(StageFailure("big.bin", StageFailureReason.TOO_LARGE)), state.failures)
        assertFalse(state.isEmpty)
    }

    @Test
    fun whenNothingCouldBeCopiedOnlyTheFailureIsHeldUntilDismissed() {
        val uploads = uploads(documents)
        uploads.receive(listOf("big"))

        assertEquals(0, uploads.state.value.waiting)
        assertFalse(uploads.state.value.isEmpty)
        uploads.dismissFailures()
        assertTrue(uploads.state.value.isEmpty)
    }

    @Test
    fun sentDocumentsAreRemovedFromDiskButStayListedForTheDoneScreen() {
        val uploads = uploads(documents)
        uploads.receive(listOf("a", "b"))

        uploads.deleteFiles(listOf("content://staged/a.txt"))

        assertEquals(listOf("b.txt"), stagedFiles().map { it.name })
        assertEquals(2, uploads.state.value.staged.size)
    }

    @Test
    fun discardingEmptiesTheQueueAndTheDisk() {
        val uploads = uploads(documents)
        uploads.receive(listOf("a", "b"))
        uploads.discard()

        assertTrue(uploads.state.value.isEmpty)
        assertTrue(stagedFiles().isEmpty())
    }

    @Test
    fun aDocumentSharedAgainAfterDiscardingIsCopiedAgain() {
        val uploads = uploads(documents)
        uploads.receive(listOf("a"))
        uploads.discard()
        uploads.receive(listOf("a"))

        assertEquals(listOf("a.txt"), uploads.state.value.staged.map { it.name })
    }

    @Test
    fun anUnsentCopyIsKeptForADay() {
        val hour = 60 * 60 * 1000L
        val uploads = uploads(FakeSharedContent())
        val kept = File(temporary.root, "incoming/kept").also { it.mkdirs(); it.setLastModified(100 * hour) }

        uploads.sweep(123 * hour)
        assertTrue(kept.exists())

        uploads.sweep(125 * hour)
        assertFalse(kept.exists())
    }
}
