package pl.dmq.peering.ssh.transport

import java.util.UUID

/** What a save asks of the server's files. Every failure is an [SshFailure.Browse]. */
interface WritableFiles {
    fun exists(path: String): Boolean

    fun size(path: String): Long

    /** Opens [path] emptied, keeping its mode, owner and any link to it, or makes it. A throw means nothing was touched. */
    fun openEmptied(path: String): FileSink

    /** Makes a file only its owner can read; refused when the name is taken. */
    fun openPrivate(path: String): FileSink

    /** Hands the whole of [path] to [onPiece], in order. */
    fun read(path: String, onPiece: (ByteArray) -> Unit)

    fun remove(path: String)
}

/** A file open for writing from its start. Closing twice is harmless. */
interface FileSink : AutoCloseable {
    fun write(bytes: ByteArray)
}

/**
 * Replaces a file without a moment in which neither version is whole. Opening it for writing empties it, so a link lost
 * halfway used to leave a stump: the pieces go to a second file first, and that goes once the file holds them.
 * Not a rename over the original: that would change its owner and mode, and turn a link into a plain file.
 */
class ReplacingUpload(private val files: WritableFiles, private val path: String) : SftpUpload {
    /** Null where the file is new, or its folder takes no new files, which is no reason to refuse a save into a file that can be written. */
    private var copy: String? = null
    private val sink: FileSink
    private var written = 0L

    init {
        val opened = if (files.exists(path)) openCopy() else null
        sink = opened ?: files.openEmptied(path)
    }

    private fun openCopy(): FileSink? {
        val name = copyPath(path)
        return try {
            files.openPrivate(name).also { copy = name }
        } catch (_: SshFailure.Browse) {
            null
        }
    }

    override fun write(bytes: ByteArray) {
        sink.write(bytes)
        written += bytes.size
    }

    override fun finish(): Long {
        sink.close()
        copy?.let(::moveIn)
        return files.size(path)
    }

    /** Given up before [finish]: the original was never opened, so only the unfinished copy goes. */
    override fun close() {
        sink.runCatching { close() }
        copy?.let(::dropCopy)
    }

    private fun moveIn(from: String) {
        if (files.size(from) != written) throw SshFailure.Browse("The server did not keep the whole file, so nothing was changed.")
        val original = files.openEmptied(path)
        // From here the original is no longer whole, so the copy stays unless everything arrived.
        copy = null
        try {
            original.use { carry(from, it) }
        } catch (_: SshFailure.Browse) {
            throw SshFailure.Browse(
                "The save did not finish, so the file may be incomplete. The whole new version is next to it as ${from.substringAfterLast('/')}.",
            )
        }
        dropCopy(from)
    }

    private fun carry(from: String, into: FileSink) {
        var carried = 0L
        files.read(from) { piece ->
            into.write(piece)
            carried += piece.size
        }
        if (carried != written) throw SshFailure.Browse("The copy ended early.")
    }

    private fun dropCopy(name: String) {
        copy = null
        files.runCatching { remove(name) }
    }

    companion object {
        internal fun copyPath(path: String): String {
            val nameStart = path.lastIndexOf('/') + 1
            val unique = UUID.randomUUID().toString().take(8)
            return "${path.substring(0, nameStart)}.${path.substring(nameStart)}.peering-$unique"
        }
    }
}
