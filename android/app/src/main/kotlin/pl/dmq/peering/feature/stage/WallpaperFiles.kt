package pl.dmq.peering.feature.stage

import java.io.File
import java.io.IOException
import java.security.MessageDigest

/** One JPEG per Mac in [directory], named by a hash of the host id, with the oldest dropped past [maxFiles]. A cache: losing any of it costs only the dark stage. */
internal class WallpaperFiles(
    private val directory: File,
    private val maxFiles: Int = MAX_FILES,
    private val maxBytes: Int = MAX_BYTES,
) {
    /** Keeps [jpeg] for [hostId]. A picture larger than the cap, or empty, is not kept. */
    @Synchronized
    fun write(hostId: String, jpeg: ByteArray) {
        if (jpeg.isEmpty() || jpeg.size > maxBytes) return
        if (!directory.isDirectory && !directory.mkdirs()) throw IOException("Cannot create ${directory.name}")
        val target = fileFor(hostId)
        val partial = File(directory, "${target.name}.part")
        partial.writeBytes(jpeg)
        if (!partial.renameTo(target)) {
            partial.delete()
            throw IOException("Cannot replace ${target.name}")
        }
        evictOldest()
    }

    @Synchronized
    fun read(hostId: String): ByteArray? = fileFor(hostId).takeIf { it.isFile }?.readBytes()

    @Synchronized
    fun delete(hostId: String) {
        fileFor(hostId).delete()
    }

    private fun evictOldest() {
        val kept = directory.listFiles { file -> file.name.endsWith(SUFFIX) }.orEmpty().sortedBy { it.lastModified() }
        kept.take((kept.size - maxFiles).coerceAtLeast(0)).forEach { it.delete() }
    }

    private fun fileFor(hostId: String): File {
        val digest = MessageDigest.getInstance("SHA-256").digest(hostId.toByteArray(Charsets.UTF_8))
        return File(directory, digest.take(HASH_BYTES).joinToString("") { "%02x".format(it) } + SUFFIX)
    }

    companion object {
        fun inCache(cacheDir: File) = WallpaperFiles(File(cacheDir, "wallpapers"))

        const val MAX_FILES = 32
        const val MAX_BYTES = 1_048_576
        private const val HASH_BYTES = 16
        private const val SUFFIX = ".jpg"
    }
}
