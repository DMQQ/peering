package pl.dmq.peering.feature.files

import java.io.File
import java.security.MessageDigest

private const val MAX_AGE_MILLIS = 24L * 60 * 60 * 1000

/** Where the files the computer offered are written before they are shared: one folder per offer inside the shared cache. */
internal object ReceivedFiles {
    private const val PREFIX = "received-"
    private const val FALLBACK_NAME = "received-file"
    private const val MAX_NAME = 120
    private const val ID_DIGITS = 32

    /** A folder name from a hash of the offer's id, so two ids never share a folder however they look. */
    fun directoryFor(shared: File, offerId: String): File {
        val digest = MessageDigest.getInstance("SHA-256").digest(offerId.toByteArray())
        return File(shared, PREFIX + digest.joinToString("") { "%02x".format(it) }.take(ID_DIGITS))
    }

    /** The computer's file name made safe to create here: no path pieces or control characters, a bounded length, never `.` or `..`. */
    fun safeName(name: String): String {
        val cleaned = name.filterNot { it.isISOControl() }.replace('/', '_').replace('\\', '_').trim().take(MAX_NAME)
        return if (cleaned.isEmpty() || cleaned.all { it == '.' }) FALLBACK_NAME else cleaned
    }

    /** Deletes the folders of offers older than a day, which nothing refers to any more. */
    fun pruneOld(shared: File, now: Long = System.currentTimeMillis()) {
        shared.listFiles { file -> file.isDirectory && file.name.startsWith(PREFIX) }.orEmpty()
            .filter { now - it.lastModified() > MAX_AGE_MILLIS }
            .forEach { it.deleteRecursively() }
    }

    fun delete(shared: File, offerId: String) {
        directoryFor(shared, offerId).deleteRecursively()
    }
}
