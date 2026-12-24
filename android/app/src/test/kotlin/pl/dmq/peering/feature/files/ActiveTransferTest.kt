package pl.dmq.peering.feature.files

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import pl.dmq.peering.session.files.FileBrowserState
import pl.dmq.peering.session.files.FileDownloadPlan
import pl.dmq.peering.session.files.FileTransfer
import pl.dmq.peering.session.files.FileUpload
import pl.dmq.peering.session.files.FolderUploadProgress

class ActiveTransferTest {
    private fun download(isFolder: Boolean, readPath: String?) =
        FileTransfer.Running(FileDownloadPlan("s", "/a/Trip", isFolder, readPath))

    @Test
    fun aFolderIsZippedFirstAndThenDownloadedAsTheZip() {
        assertEquals(ActiveTransfer.Zipping("Trip"), ActiveTransfer.of(FileBrowserState(transfer = download(true, null))))
        assertEquals(ActiveTransfer.Download("Trip.zip", null), ActiveTransfer.of(FileBrowserState(transfer = download(true, "/tmp/z"))))
    }

    @Test
    fun aDownloadComesBeforeAnUploadAndAFolderRunBeforeItsFiles() {
        val upload = FileUpload.Running("/a/b.txt", 1, 2)
        val folder = FolderUploadProgress(1, 3, "b.txt")
        val both = FileBrowserState(transfer = download(false, "/a/Trip"), upload = upload)
        assertEquals(ActiveTransfer.Download("Trip", null), ActiveTransfer.of(both))
        assertEquals(ActiveTransfer.Folder(folder), ActiveTransfer.of(FileBrowserState(upload = upload, folderUpload = folder)))
        assertEquals(ActiveTransfer.Upload("b.txt"), ActiveTransfer.of(FileBrowserState(upload = upload)))
        assertNull(ActiveTransfer.of(FileBrowserState(folderUpload = folder.copy(isRunning = false))))
    }

    @Test
    fun aLongNameKeepsItsStartAndItsEnd() {
        val cut = ActiveTransfer.shortened("a".repeat(40) + ".mov")
        assertEquals("a".repeat(14) + "…" + "a".repeat(9) + ".mov", cut)
    }
}
