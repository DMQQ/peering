package pl.dmq.peering.feature.settings

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class LogArchiveTest {
    @get:Rule val folder = TemporaryFolder()

    private fun archive(maximumBytes: Long = 4_000) = LogArchive(File(folder.root, "logs"), maximumBytes)

    @Test
    fun theOldestLinesGoFirstOnceTheCapIsReached() {
        val archive = archive(maximumBytes = 200)

        repeat(50) { archive.append("line $it of the log") }

        val kept = archive.contents()
        assertTrue(kept.toByteArray().size <= 200)
        assertTrue(kept.endsWith("line 49 of the log\n"))
        assertFalse(kept.contains("line 0 of"))
    }

    @Test
    fun clearingForgetsEverythingLoggedSoFar() {
        val archive = archive()
        archive.append("before")

        archive.clear()
        archive.append("after")

        assertEquals("after\n", archive.contents())
    }

    @Test
    fun theExportIsTheHeaderThenTheLog() {
        val archive = archive()
        archive.append("a line")

        assertEquals("Peering 1\n\n--- log ---\na line\n", archive.export("Peering 1"))
    }

    @Test
    fun addressesDoNotReachTheArchive() {
        assertEquals("dialled <private>:9999 and [<private>]", redactAddresses("dialled 192.168.1.20:9999 and [fe80::1ff:fe23:4567:890a]"))
        assertEquals("at 12:30:05 over 1.2", redactAddresses("at 12:30:05 over 1.2"))
    }
}
