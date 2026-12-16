package pl.dmq.peering.feature.share

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class SharedStagingTest {
    @get:Rule
    val temporary = TemporaryFolder()

    private fun staging(content: SharedContent, perFile: Long = 1_000, total: Long = 10_000): SharedStaging =
        SharedStaging(File(temporary.root, "incoming"), content, { "content://staged/${it.name}" }, perFile, total)

    private fun stage(staging: SharedStaging, vararg addresses: String, held: Long = 0) =
        runBlocking { staging.stage(addresses.toList(), held) }

    @Test
    fun aDocumentIsCopiedUnderTheNameTheSenderGaveIt() {
        val staging = staging(FakeSharedContent(mapOf("a" to "hello".toByteArray()), names = mapOf("a" to "notes.txt")))

        val result = stage(staging, "a")

        val share = result.staged.single()
        assertEquals("notes.txt", share.name)
        assertEquals("hello", share.file.readText())
        assertEquals(5L, share.bytes)
        assertEquals("content://staged/notes.txt", share.address)
        assertTrue(result.failures.isEmpty())
    }

    @Test
    fun twoDocumentsWithTheSameNameDoNotOverwriteEachOther() {
        val staging = staging(FakeSharedContent(mapOf("a" to "one".toByteArray(), "b" to "two".toByteArray()), names = mapOf("a" to "x.txt", "b" to "x.txt")))

        val result = stage(staging, "a", "b")

        assertEquals(listOf("one", "two"), result.staged.map { it.file.readText() })
    }

    @Test
    fun aGrantTheSenderTookBackIsReportedAsUnreadableAndLeavesNothingBehind() {
        val staging = staging(FakeSharedContent(names = mapOf("a" to "gone.txt"), revoked = setOf("a")))

        val result = stage(staging, "a")

        assertEquals(listOf(StageFailure("gone.txt", StageFailureReason.UNREADABLE)), result.failures)
        assertTrue(File(temporary.root, "incoming").listFiles().orEmpty().isEmpty())
    }

    @Test
    fun aDocumentOverTheCeilingIsRefusedAndRemovedEvenWhenItsSizeWasNeverDeclared() {
        val staging = staging(FakeSharedContent(mapOf("big" to ByteArray(2_000)), names = mapOf("big" to "big.bin")), perFile = 1_000)

        val result = stage(staging, "big")

        assertEquals(listOf(StageFailure("big.bin", StageFailureReason.TOO_LARGE)), result.failures)
        assertTrue(File(temporary.root, "incoming").listFiles().orEmpty().isEmpty())
    }

    @Test
    fun theTotalHeldCountsAgainstEachNewDocument() {
        val content = FakeSharedContent(mapOf("a" to ByteArray(600), "b" to ByteArray(600)), names = mapOf("a" to "a", "b" to "b"))
        val staging = staging(content, perFile = 1_000, total = 1_000)

        val result = stage(staging, "a", "b")

        assertEquals(listOf("a"), result.staged.map { it.name })
        assertEquals(listOf(StageFailure("b", StageFailureReason.NO_ROOM)), result.failures)
    }

    @Test
    fun oneRefusedDocumentDoesNotStopTheOthers() {
        val content = FakeSharedContent(mapOf("ok" to "fine".toByteArray()), names = mapOf("bad" to "bad.txt", "ok" to "ok.txt"), revoked = setOf("bad"))

        val result = stage(staging(content), "bad", "ok")

        assertEquals(listOf("ok.txt"), result.staged.map { it.name })
        assertEquals(1, result.failures.size)
    }

    @Test
    fun deletingAStagedDocumentRemovesItsFolder() {
        val staging = staging(FakeSharedContent(mapOf("a" to "x".toByteArray()), names = mapOf("a" to "a.txt")))
        val share = stage(staging, "a").staged.single()

        staging.delete(listOf(share))

        assertFalse(share.file.exists())
        assertFalse(share.file.parentFile!!.exists())
    }

    @Test
    fun sweepingRemovesOldCopiesAndKeepsRecentOnes() {
        val folder = File(temporary.root, "incoming")
        val old = File(folder, "old").also { it.mkdirs(); File(it, "a.txt").writeText("x"); it.setLastModified(1_000) }
        val recent = File(folder, "recent").also { it.mkdirs(); File(it, "b.txt").writeText("y"); it.setLastModified(9_000) }

        staging(FakeSharedContent()).sweep(nowMillis = 10_000, maxAgeMillis = 5_000)

        assertFalse(old.exists())
        assertTrue(recent.exists())
    }

    @Test
    fun aNameIsMadeSafeToWriteInsideItsFolder() {
        assertEquals("a_b_c.txt", safeName("a/b\\c.txt"))
        assertEquals("_.._passwd", safeName("../../passwd"))
        assertEquals("shared file", safeName("   "))
        assertEquals("shared file", safeName("..."))
        assertEquals(120, safeName("x".repeat(300) + ".png").length)
        assertTrue(safeName("x".repeat(300) + ".png").endsWith(".png"))
    }
}
