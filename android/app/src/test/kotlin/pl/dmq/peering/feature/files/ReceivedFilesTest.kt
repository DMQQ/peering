package pl.dmq.peering.feature.files

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ReceivedFilesTest {
    private val shared = Files.createTempDirectory("shared").toFile()

    @Test
    fun idsThatOnlyDifferInPunctuationGetDifferentFolders() {
        assertNotEquals(ReceivedFiles.directoryFor(shared, "a-b"), ReceivedFiles.directoryFor(shared, "ab"))
    }

    @Test
    fun aLongIdStillMakesAShortFolderName() {
        assertEquals("received-".length + 32, ReceivedFiles.directoryFor(shared, "x".repeat(500)).name.length)
    }

    @Test
    fun pathPiecesAndControlCharactersAreRemovedFromTheName() {
        assertEquals("a_b_c.txt", ReceivedFiles.safeName("a/b\\c.txt"))
        assertEquals("ab.txt", ReceivedFiles.safeName("a\u0000b\n.txt"))
    }

    @Test
    fun aNameThatIsEmptyOrOnlyDotsFallsBackToAPlainName() {
        listOf("", "   ", ".", "..", "...", "\u0001").forEach { assertEquals("received-file", ReceivedFiles.safeName(it)) }
    }

    @Test
    fun aNameIsCutToTwoHundredAndFortyBytesWhateverTheScript() {
        assertEquals(240, ReceivedFiles.safeName("n".repeat(400)).toByteArray().size)
        assertTrue(ReceivedFiles.safeName("\u6f22".repeat(200)).toByteArray().size <= 240)
    }

    @Test
    fun aCutNeverSplitsASurrogatePairAndKeepsAShortExtension() {
        val name = "\uD83D\uDE00".repeat(100) + ".pdf"
        val safe = ReceivedFiles.safeName(name)

        assertTrue(safe.endsWith(".pdf"))
        assertTrue(safe.toByteArray().size <= 240)
        assertEquals(safe, String(safe.toByteArray(), Charsets.UTF_8))
    }

    @Test
    fun foldersOlderThanADayGoAndFreshOnesAndOtherFilesStay() {
        val now = 10L * 24 * 3600 * 1000
        val old = File(shared, "received-old").apply { mkdirs(); File(this, "f").writeText("x"); setLastModified(now - 25 * 3600 * 1000) }
        val fresh = File(shared, "received-fresh").apply { mkdirs(); setLastModified(now - 3600 * 1000) }
        val other = File(shared, "other").apply { mkdirs(); setLastModified(0) }

        ReceivedFiles.pruneOld(shared, now)

        assertFalse(old.exists())
        assertTrue(fresh.exists())
        assertTrue(other.exists())
    }

    @Test
    fun deletingAnOfferRemovesItsFolderWithTheFile() {
        val directory = ReceivedFiles.directoryFor(shared, "offer").apply { mkdirs() }
        File(directory, "report.pdf").writeText("x")

        ReceivedFiles.delete(shared, "offer")

        assertFalse(directory.exists())
    }
}
