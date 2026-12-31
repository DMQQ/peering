package pl.dmq.peering.sshj

import net.schmizz.sshj.sftp.FileAttributes
import net.schmizz.sshj.sftp.OpenMode
import net.schmizz.sshj.sftp.RemoteFile
import net.schmizz.sshj.sftp.SFTPClient
import pl.dmq.peering.ssh.transport.FileSink
import pl.dmq.peering.ssh.transport.WritableFiles
import java.io.IOException
import java.util.EnumSet

internal class SshjWritableFiles(private val sftp: SFTPClient) : WritableFiles {
    override fun exists(path: String): Boolean = try {
        sftp.stat(path)
        true
    } catch (_: IOException) {
        false
    }

    override fun size(path: String): Long = guarded { sftp.size(path) }

    override fun openEmptied(path: String): FileSink = guarded {
        sink(sftp.open(path, EnumSet.of(OpenMode.WRITE, OpenMode.CREAT, OpenMode.TRUNC)))
    }

    override fun openPrivate(path: String): FileSink = guarded {
        val ownerOnly = FileAttributes.Builder().withPermissions(OWNER_ONLY).build()
        sink(sftp.open(path, EnumSet.of(OpenMode.WRITE, OpenMode.CREAT, OpenMode.EXCL), ownerOnly))
    }

    override fun read(path: String, onPiece: (ByteArray) -> Unit) = guarded {
        sftp.open(path).use { file ->
            file.ReadAheadRemoteFileInputStream(READS_AHEAD).use { input ->
                val buffer = ByteArray(PIECE_BYTES)
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    if (count > 0) onPiece(buffer.copyOf(count))
                }
            }
        }
    }

    override fun remove(path: String) = guarded { sftp.rm(path) }

    private fun sink(file: RemoteFile) = object : FileSink {
        private var written = 0L
        private var isOpen = true

        override fun write(bytes: ByteArray) {
            guarded { file.write(written, bytes, 0, bytes.size) }
            written += bytes.size
        }

        override fun close() {
            if (!isOpen) return
            isOpen = false
            guarded { file.close() }
        }
    }

    private companion object {
        /** 0600, which Kotlin has no octal for. */
        const val OWNER_ONLY = 0x180
        const val PIECE_BYTES = 32 * 1024
        const val READS_AHEAD = 16
    }
}
