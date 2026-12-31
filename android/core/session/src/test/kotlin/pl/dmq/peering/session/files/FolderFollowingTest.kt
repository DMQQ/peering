package pl.dmq.peering.session.files

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.wire.RemoteEntryKind
import pl.dmq.peering.wire.RemoteFileOperation

class FolderFollowingTest {
    private val rename = RemoteFileOperation.Rename("/Users/alex/Projects", "Work")
    private val delete = RemoteFileOperation.Delete("/Users/alex/Projects")

    @Test
    fun aRenamedFolderIsFollowedToItsNewName() {
        assertEquals("/Users/alex/Work", rename.folderAfter("/Users/alex/Projects"))
        assertEquals("/C:/Data/New", RemoteFileOperation.Rename("/C:/Data/Old", "New").folderAfter("/C:/Data/Old"))
    }

    @Test
    fun aBrowserDeeperInsideARenamedFolderKeepsItsPlace() {
        assertEquals("/Users/alex/Work/app/Sources", rename.folderAfter("/Users/alex/Projects/app/Sources"))
    }

    @Test
    fun aDeletedFolderIsLeftForTheNearestOneStanding() {
        assertEquals("/Users/alex", delete.folderAfter("/Users/alex/Projects"))
        assertEquals("/Users/alex", delete.folderAfter("/Users/alex/Projects/app/Sources"))
    }

    @Test
    fun aChangeBesideOrBelowTheFolderLeavesItWhereItIs() {
        val elsewhere = listOf(
            rename,
            delete,
            RemoteFileOperation.Rename("/Users/alex/Projects2/app", "site"),
            RemoteFileOperation.Delete("/Users/alex/Projects2/app"),
            RemoteFileOperation.Create("/Users/alex/Projects2/notes", RemoteEntryKind.FOLDER),
        )
        assertEquals(elsewhere.map { null }, elsewhere.map { it.folderAfter("/Users/alex/Projects2") })
    }
}
