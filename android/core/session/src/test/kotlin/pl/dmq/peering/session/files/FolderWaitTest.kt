package pl.dmq.peering.session.files

import org.junit.Assert.assertEquals
import org.junit.Test

class FolderWaitTest {
    private fun wait(path: String?, vararg alreadyRead: String) = FolderWait.of(path, alreadyRead.toSet())

    @Test
    fun aFolderMacOSAsksAboutMayBeWaitingForThatQuestion() {
        listOf("/Users/me/Desktop", "/Users/me/Documents/Work", "/Users/me/Downloads", "/Volumes/Backup/2026")
            .forEach { assertEquals(it, FolderWait.MAY_NEED_PERMISSION, wait(it)) }
    }

    @Test
    fun aFolderMacOSNeverAsksAboutIsOnlySlow() {
        listOf("/Users/me", "/Users/me/Music", "/Users/me/Desktop files", "/Volumes", "/opt", "/C:/Users/me/Desktop", null)
            .forEach { assertEquals(it, FolderWait.SLOW, wait(it)) }
    }

    @Test
    fun aFolderAlreadyReadOrOneBesideItUnderTheSamePermissionWasAllowed() {
        assertEquals(FolderWait.SLOW, wait("/Users/me/Desktop", "/Users/me/Desktop"))
        assertEquals(FolderWait.SLOW, wait("/Users/me/Desktop/New", "/Users/me/Desktop"))
        assertEquals(FolderWait.MAY_NEED_PERMISSION, wait("/Users/me/Downloads", "/Users/me/Desktop"))
        assertEquals(FolderWait.SLOW, wait("/Volumes/Backup/a", "/Volumes/Backup"))
    }
}
