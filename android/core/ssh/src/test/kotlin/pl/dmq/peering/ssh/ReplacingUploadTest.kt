package pl.dmq.peering.ssh

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import pl.dmq.peering.ssh.transport.FileSink
import pl.dmq.peering.ssh.transport.ReplacingUpload
import pl.dmq.peering.ssh.transport.SshFailure
import pl.dmq.peering.ssh.transport.WritableFiles

/** Saving over a file on a server, when each step of it can fail. */
class ReplacingUploadTest {
    /** A server's folder, which can refuse a file or lose the link partway through one. */
    private class Folder(vararg initial: Pair<String, String>) : WritableFiles {
        val files = mutableMapOf(*initial)
        val privateFiles = mutableSetOf<String>()

        /** Decides by path what goes wrong. */
        var isRefused: (String) -> Boolean = { false }
        var isCutShort: (String) -> Boolean = { false }

        /** The disk is full and the server says nothing: writes past two bytes vanish. */
        var dropsQuietly: (String) -> Boolean = { false }

        override fun exists(path: String) = path in files

        override fun size(path: String) = files.getValue(path).length.toLong()

        override fun openEmptied(path: String): FileSink {
            if (isRefused(path)) throw SshFailure.Browse(DENIED)
            files[path] = ""
            return sink(path)
        }

        override fun openPrivate(path: String): FileSink {
            if (isRefused(path) || path in files) throw SshFailure.Browse(DENIED)
            files[path] = ""
            privateFiles += path
            return sink(path)
        }

        override fun read(path: String, onPiece: (ByteArray) -> Unit) =
            files.getValue(path).chunked(3).forEach { onPiece(it.encodeToByteArray()) }

        override fun remove(path: String) {
            files.remove(path)
        }

        private fun sink(path: String) = object : FileSink {
            override fun write(bytes: ByteArray) {
                val whole = files.getValue(path) + bytes.decodeToString()
                files[path] = if (isCutShort(path) || dropsQuietly(path)) whole.take(2) else whole
                if (isCutShort(path)) throw SshFailure.Browse(LOST)
            }

            override fun close() = Unit
        }
    }

    private fun save(folder: Folder, path: String = PATH): Long = ReplacingUpload(folder, path).run {
        try {
            write("new ".encodeToByteArray())
            write("version".encodeToByteArray())
            finish()
        } finally {
            close()
        }
    }

    private fun refusal(action: () -> Unit): String {
        try {
            action()
        } catch (failure: SshFailure.Browse) {
            return failure.reason
        }
        fail("expected the save to fail")
        error("unreachable")
    }

    @Test
    fun aFinishedSaveLeavesTheNewVersionAndNothingBesideIt() {
        val folder = Folder(PATH to "old version")
        assertEquals(11L, save(folder))
        assertEquals(mapOf(PATH to "new version"), folder.files)
    }

    @Test
    fun aLinkLostPartwayThroughTheFileLeavesTheWholeNewVersionBesideItAndSaysWhere() {
        val folder = Folder(PATH to "old version")
        folder.isCutShort = { it == PATH }

        val message = refusal { save(folder) }

        val copy = folder.files.entries.single { it.key != PATH }
        assertEquals("new version", copy.value)
        assertTrue(copy.key.startsWith("/srv/app/."))
        assertEquals("the copy of a private file must not be readable by others", setOf(copy.key), folder.privateFiles)
        assertTrue(message, copy.key.substringAfterLast('/') in message)
    }

    @Test
    fun aLinkOrDiskThatFailsBeforeTheFileIsOpenedLeavesTheOldVersionWhole() {
        val folder = Folder(PATH to "old version")
        folder.isCutShort = { it != PATH }
        assertEquals(LOST, refusal { save(folder) })
        assertEquals(mapOf(PATH to "old version"), folder.files)
    }

    @Test
    fun aCopyTheServerCutShortWithoutSayingSoNeverReplacesTheFile() {
        val folder = Folder(PATH to "old version")
        folder.dropsQuietly = { it != PATH }
        refusal { save(folder) }
        assertEquals(mapOf(PATH to "old version"), folder.files)
    }

    @Test
    fun aFileThatMayNotBeWrittenIsRefusedWithTheServersReasonAndNoCopyIsLeft() {
        val folder = Folder(PATH to "old version")
        folder.isRefused = { it == PATH }
        assertEquals(DENIED, refusal { save(folder) })
        assertEquals(mapOf(PATH to "old version"), folder.files)
    }

    @Test
    fun aFolderThatTakesNoNewFilesStillLetsAFileInItBeSaved() {
        val folder = Folder(PATH to "old version")
        folder.isRefused = { it != PATH }
        assertEquals(11L, save(folder))
        assertEquals(mapOf(PATH to "new version"), folder.files)
    }

    @Test
    fun aNewFileIsWrittenOnceWithTheServersUsualAccess() {
        val folder = Folder()
        save(folder)
        assertEquals(mapOf(PATH to "new version"), folder.files)
        assertTrue(folder.privateFiles.isEmpty())
    }

    @Test
    fun twoCopiesOfOneFileNeverShareAName() {
        for (path in listOf(PATH, "run.sh")) {
            val first = ReplacingUpload.copyPath(path)
            assertFalse(first == ReplacingUpload.copyPath(path))
            assertTrue(first, first.startsWith(path.replace("run.sh", ".run.sh.peering-")))
        }
    }

    private companion object {
        const val PATH = "/srv/app/run.sh"
        const val DENIED = "denied"
        const val LOST = "lost"
    }
}
