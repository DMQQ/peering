package pl.dmq.peering.session.files

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import pl.dmq.peering.wire.RemoteDirectoryEntry
import java.time.ZoneOffset

class FolderArrangementTest {
    private val now = 800_000_000.0

    private fun entry(name: String, folder: Boolean = false, size: Long = 0, hoursAgo: Double? = null) = RemoteDirectoryEntry(
        name = name, isDirectory = folder, isSymlink = false, size = size, permissions = "rw-",
        modified = hoursAgo?.let { now - it * 3600 },
    )

    private fun names(arrangement: FolderArrangement, entries: List<RemoteDirectoryEntry>) =
        arrangement.apply(entries, now, ZoneOffset.UTC).map { it.name }

    private val sample = listOf(
        entry("b.mov", size = 400_000_000, hoursAgo = 2.0),
        entry("Docs", folder = true, hoursAgo = 50.0),
        entry("a.txt", size = 10, hoursAgo = 30.0),
        entry("c.png", size = 2_000),
        entry("Archive", folder = true, hoursAgo = 1.0),
    )

    @Test
    fun theDefaultKeepsTheMacsOrder() {
        assertEquals(listOf("b.mov", "Docs", "a.txt", "c.png", "Archive"), names(FolderArrangement(), sample))
    }

    @Test
    fun sortingByNameKeepsFoldersAboveFiles() {
        assertEquals(listOf("Docs", "Archive", "c.png", "b.mov", "a.txt"), names(FolderArrangement(descending = true), sample))
    }

    @Test
    fun sortingBySizeOrdersFilesAndLeavesFoldersByName() {
        val arrangement = FolderArrangement(order = FolderArrangement.Order.SIZE, descending = true)
        assertEquals(listOf("Docs", "Archive", "b.mov", "c.png", "a.txt"), names(arrangement, sample))
    }

    @Test
    fun sortingByDateGivesNewestFirstAndUndatedLast() {
        val arrangement = FolderArrangement(order = FolderArrangement.Order.MODIFIED, descending = true)
        assertEquals(listOf("Archive", "Docs", "b.mov", "a.txt", "c.png"), names(arrangement, sample))
    }

    @Test
    fun sortingByKindGroupsExtensions() {
        val arrangement = FolderArrangement(order = FolderArrangement.Order.KIND)
        assertEquals(listOf("Archive", "Docs", "b.mov", "c.png", "a.txt"), names(arrangement, sample))
    }

    @Test
    fun namesCompareNumbersByValueWithoutCase() {
        val entries = listOf(entry("file10"), entry("File2"), entry("file1"))
        assertEquals(listOf("file10", "File2", "file1"), names(FolderArrangement(descending = true), entries))
    }

    @Test
    fun theTodayChipKeepsOnlyWhatChangedOnTheDay() {
        assertEquals(listOf("b.mov", "Archive"), names(FolderArrangement(modifiedToday = true), sample))
    }

    @Test
    fun theLargeChipKeepsOnlyBigFilesNotFolders() {
        assertEquals(listOf("b.mov"), names(FolderArrangement(largeOnly = true), sample))
    }

    @Test
    fun theChipsCombine() {
        val arrangement = FolderArrangement(modifiedToday = true, largeOnly = true)
        assertEquals(listOf("b.mov"), names(arrangement, sample))
        assertFalse(arrangement == FolderArrangement())
    }

    @Test
    fun searchIgnoresCaseAndAccents() {
        assertEquals(true, FileNameMatch.matches("Café menu.txt", " cafe "))
        assertEquals(true, FileNameMatch.matches("cafe", "CAFÉ"))
        assertEquals(false, FileNameMatch.matches("Cafe", "tea"))
    }

    @Test
    fun kindIsReadFromTheExtension() {
        assertEquals(FileKind.FOLDER, FileKind.of("x.png", isDirectory = true))
        assertEquals(FileKind.IMAGE, FileKind.of("x.HEIC", isDirectory = false))
        assertEquals(FileKind.DOCUMENT, FileKind.of("x.pdf", isDirectory = false))
        assertEquals(FileKind.CODE, FileKind.of("x.json", isDirectory = false))
        assertEquals(FileKind.EXECUTABLE, FileKind.of("run", isDirectory = false, isExecutable = true))
        assertEquals(FileKind.ARCHIVE, FileKind.of("x.dmg", isDirectory = false, isExecutable = true))
        assertEquals(FileKind.OTHER, FileKind.of(".env", isDirectory = false))
    }
}
