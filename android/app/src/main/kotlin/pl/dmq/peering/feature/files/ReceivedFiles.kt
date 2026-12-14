package pl.dmq.peering.feature.files

import java.io.File
import java.security.MessageDigest

private const val MAX_AGE_MILLIS = 24L * 60 * 60 * 1000

/** Where the files the computer offered are written before they are shared: one folder per offer inside the shared cache. */
internal object ReceivedFiles {
    private const val PREFIX = "received-"
    private const val FALLBACK_NAME = "received-file"
    private const val MAX_NAME_BYTES = 240
    private const val MAX_EXTENSION_CHARS = 8
    private const val ID_DIGITS = 32

    /** A folder name from a hash of the offer's id, so two ids never share a folder however they look. */
    fun directoryFor(shared: File, offerId: String): File {
        val digest = MessageDigest.getInstance("SHA-256").digest(offerId.toByteArray())
        return File(shared, PREFIX + digest.joinToString("") { "%02x".format(it) }.take(ID_DIGITS))
    }

    /** The computer's file name made safe to create here: no path pieces or control characters, a bounded length, never `.` or `..`. */
    fun safeName(name: String): String {
        val cleaned = cut(name.filterNot { it.isISOControl() }.replace('/', '_').replace('\\', '_').trim())
        return if (cleaned.isEmpty() || cleaned.all { it == '.' }) FALLBACK_NAME else cleaned
    }

    /** Cuts to [MAX_NAME_BYTES] of UTF-8 (a file name is limited in bytes, not characters), on a code point boundary and keeping a short extension. */
    private fun cut(name: String): String {
        if (bytes(name) <= MAX_NAME_BYTES) return name
        val dot = name.lastIndexOf('.')
        val extension = if (dot > 0 && name.length - dot - 1 <= MAX_EXTENSION_CHARS) name.substring(dot) else ""
        val stem = if (extension.isEmpty()) name else name.substring(0, dot)
        return fit(stem, MAX_NAME_BYTES - bytes(extension)) + extension
    }

    private fun fit(text: String, limit: Int): String {
        var used = 0
        var end = 0
        while (end < text.length) {
            val point = text.codePointAt(end)
            val size = bytes(String(Character.toChars(point)))
            if (used + size > limit) break
            used += size
            end += Character.charCount(point)
        }
        return text.substring(0, end)
    }

    private fun bytes(text: String): Int = text.toByteArray(Charsets.UTF_8).size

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
